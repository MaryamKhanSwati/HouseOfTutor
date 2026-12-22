using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services
{
    /// <summary>Attendance read models shared by the tutor, student and parent endpoints.</summary>
    public static class AttendanceReports
    {
        public static double Percent(int attended, int total) =>
            total == 0 ? 0 : Math.Round(attended * 100.0 / total, 1);

        /// <summary>One row per non-visiting study group the student belongs to (or has records in).</summary>
        public static async Task<List<object>> Summary(this HouseofTutorContext db, int studentId)
        {
            var records = await (
                from a in db.GroupClassAttendances
                join c in db.GroupClasses on a.GroupClassId equals c.GroupClassId
                where a.StudentId == studentId && c.Status == "Completed"
                select new { c.StudyGroupId, a.AttendanceStatus }).ToListAsync();

            var groupIds = records.Select(r => r.StudyGroupId).ToList();
            groupIds.AddRange(await db.StudyGroupMembers
                .Where(m => m.StudentId == studentId && m.Status == "Active")
                .Select(m => m.StudyGroupId).ToListAsync());

            var groups = await (
                from g in db.StudyGroups
                join c in db.Courses on g.CourseId equals c.CourseId
                join t in db.Tutors on g.TutorId equals t.TutorId
                join u in db.Users on t.UserId equals u.UserId
                where groupIds.Contains(g.StudyGroupId) && t.TeachingMode == "Non-Visiting"
                orderby c.CourseTitle
                select new { g.StudyGroupId, g.GroupName, g.CourseId, c.CourseTitle, TutorName = u.FullName })
                .ToListAsync();

            var result = new List<object>();
            foreach (var g in groups)
            {
                var mine = records.Where(r => r.StudyGroupId == g.StudyGroupId).ToList();
                int attended = mine.Count(r => AttendanceRules.Attended(r.AttendanceStatus));
                var missed = await db.MissedTopics(g.CourseId, new[] { studentId });
                result.Add(new
                {
                    g.StudyGroupId,
                    g.GroupName,
                    g.CourseId,
                    g.CourseTitle,
                    g.TutorName,
                    TotalClasses = mine.Count,
                    AttendedClasses = attended,
                    MissedClasses = mine.Count - attended,
                    AttendancePercentage = Percent(attended, mine.Count),
                    OutstandingTopics = missed.Count(m => m.StudyGroupId == g.StudyGroupId && m.IsOutstanding)
                });
            }
            return result;
        }

        /// <summary>Full detail for one student in one group, or null if they have nothing to do with it.</summary>
        public static async Task<object?> Report(this HouseofTutorContext db, int studyGroupId, int studentId)
        {
            var group = await (
                from g in db.StudyGroups
                join c in db.Courses on g.CourseId equals c.CourseId
                join t in db.Tutors on g.TutorId equals t.TutorId
                join u in db.Users on t.UserId equals u.UserId
                where g.StudyGroupId == studyGroupId && t.TeachingMode == "Non-Visiting"
                select new { g.StudyGroupId, g.GroupName, g.CourseId, c.CourseTitle, TutorName = u.FullName })
                .FirstOrDefaultAsync();
            if (group == null) return null;

            var classes = await (
                from a in db.GroupClassAttendances
                join c in db.GroupClasses on a.GroupClassId equals c.GroupClassId
                where a.StudentId == studentId && c.StudyGroupId == studyGroupId && c.Status == "Completed"
                orderby c.ClassDate descending, c.StartTime descending
                select new { c.GroupClassId, c.ClassDate, c.StartTime, c.EndTime, a.AttendanceStatus })
                .ToListAsync();

            if (classes.Count == 0 && !await db.StudyGroupMembers.AnyAsync(m =>
                    m.StudyGroupId == studyGroupId && m.StudentId == studentId && m.Status == "Active"))
                return null;

            var classIds = classes.Select(c => c.GroupClassId).ToList();
            var classTopics = await db.GroupClassTopics.Where(t => classIds.Contains(t.GroupClassId))
                .Select(t => new { t.GroupClassId, t.TopicId }).ToListAsync();
            var missed = (await db.MissedTopics(group.CourseId, new[] { studentId }))
                .Where(m => m.StudyGroupId == studyGroupId).ToList();
            var names = await db.TopicNames(classTopics.Select(t => t.TopicId));
            var studentNames = await db.StudentNames(new[] { studentId });
            int attended = classes.Count(c => AttendanceRules.Attended(c.AttendanceStatus));

            return new
            {
                group.StudyGroupId,
                group.GroupName,
                group.CourseId,
                group.CourseTitle,
                group.TutorName,
                StudentId = studentId,
                StudentName = studentNames.GetValueOrDefault(studentId, "Student"),
                TotalClasses = classes.Count,
                AttendedClasses = attended,
                MissedClasses = classes.Count - attended,
                AttendancePercentage = Percent(attended, classes.Count),
                AbsentDates = classes.Where(c => !AttendanceRules.Attended(c.AttendanceStatus))
                    .Select(c => new { c.ClassDate, c.AttendanceStatus }),
                Classes = classes.Select(c => new
                {
                    c.GroupClassId,
                    c.ClassDate,
                    c.StartTime,
                    c.EndTime,
                    c.AttendanceStatus,
                    Topics = classTopics.Where(t => t.GroupClassId == c.GroupClassId)
                        .Select(t => new { t.TopicId, TopicName = names[t.TopicId] })
                }),
                MissedTopics = missed.OrderBy(m => m.MissedOn[0]).Select(m => new
                {
                    m.TopicId,
                    TopicName = names[m.TopicId],
                    m.MissedOn,
                    m.State,
                    m.MakeupClassId
                })
            };
        }

        /// <summary>
        /// Make-up classes matching a query. Pass viewerStudentIds to show only those students
        /// (students and parents must not see classmates' records).
        /// </summary>
        public static async Task<List<object>> Makeups(
            this HouseofTutorContext db, IQueryable<MakeupClass> query, ICollection<int>? viewerStudentIds)
        {
            var classes = await query.Include(m => m.Topics).Include(m => m.Students)
                .OrderByDescending(m => m.ClassDate).ThenByDescending(m => m.StartTime)
                .AsNoTracking().ToListAsync();

            var groupIds = classes.Select(m => m.StudyGroupId).Distinct().ToList();
            var groups = await (
                from g in db.StudyGroups
                join c in db.Courses on g.CourseId equals c.CourseId
                join t in db.Tutors on g.TutorId equals t.TutorId
                join u in db.Users on t.UserId equals u.UserId
                where groupIds.Contains(g.StudyGroupId)
                select new { g.StudyGroupId, g.GroupName, c.CourseTitle, TutorName = u.FullName })
                .ToDictionaryAsync(x => x.StudyGroupId);

            var rooms = await (
                from b in db.LtRoomBookings
                join r in db.LtRooms on b.LtRoomId equals r.LtRoomId
                where b.StudyGroupId != null && groupIds.Contains(b.StudyGroupId.Value)
                      && b.ClassDate != null && b.Status != "Cancelled"
                select new { b.StudyGroupId, b.ClassDate, b.StartTime, r.RoomName }).ToListAsync();

            var topicNames = await db.TopicNames(classes.SelectMany(m => m.Topics).Select(t => t.TopicId));
            var studentNames = await db.StudentNames(classes.SelectMany(m => m.Students).Select(s => s.StudentId));

            return classes.Select(m => (object)new
            {
                m.MakeupClassId,
                m.StudyGroupId,
                groups[m.StudyGroupId].GroupName,
                m.CourseId,
                groups[m.StudyGroupId].CourseTitle,
                groups[m.StudyGroupId].TutorName,
                m.ClassDate,
                m.StartTime,
                m.EndTime,
                m.Status,
                m.Remarks,
                RoomName = rooms.FirstOrDefault(r => r.StudyGroupId == m.StudyGroupId &&
                    r.ClassDate == m.ClassDate && r.StartTime == m.StartTime)?.RoomName,
                Topics = m.Topics.Select(t => new { t.TopicId, TopicName = topicNames[t.TopicId] }),
                Students = m.Students
                    // Tutors see the students still required; others see only their own records.
                    .Where(s => viewerStudentIds == null
                        ? s.InvitationStatus != "Rejected"
                        : viewerStudentIds.Contains(s.StudentId))
                    .Select(s => new
                    {
                        s.StudentId,
                        StudentName = studentNames.GetValueOrDefault(s.StudentId, "Student"),
                        s.AttendanceStatus,
                        IsRequired = s.InvitationStatus != "Rejected",
                        s.Remarks
                    })
            }).ToList();
        }
    }
}