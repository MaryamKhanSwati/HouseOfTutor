using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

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
            var mine = records.Where(r => r.StudyGroupId == g.StudyGroupId
                                          && AttendanceRules.Counted(r.AttendanceStatus)).ToList();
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

    private const double LowAttendancePercent = 75;
    private const int LowAttendanceMinClasses = 3; // one missed class is not enough for a warning

    /// <summary>One row per course over one-to-one, group and make-up classes, with topic progress.</summary>
    public static async Task<List<object>> CourseSummary(this HouseofTutorContext db, int studentId)
    {
        var records = await (
            from a in db.IndividualClassAttendances.AsNoTracking()
            join r in db.Requests on a.RequestId equals r.RequestId
            where a.StudentId == studentId
            select new { a.CourseId, Status = (string?)a.AttendanceStatus, r.LeaveStatus }).ToListAsync();
        records.AddRange(await (
            from a in db.GroupClassAttendances.AsNoTracking()
            join c in db.GroupClasses on a.GroupClassId equals c.GroupClassId
            where a.StudentId == studentId && c.Status == "Completed"
            select new { c.CourseId, Status = (string?)a.AttendanceStatus, LeaveStatus = (string?)null }).ToListAsync());
        records.AddRange(await (
            from s in db.MakeupClassStudents.AsNoTracking()
            join m in db.MakeupClasses on s.MakeupClassId equals m.MakeupClassId
            where s.StudentId == studentId && m.Status == "Completed" && s.AttendanceStatus != null
                  && s.InvitationStatus != "Rejected"
            select new { m.CourseId, Status = s.AttendanceStatus, LeaveStatus = (string?)null }).ToListAsync());

        var ids = records.Select(r => r.CourseId).Distinct().ToList();
        var courses = await db.Courses.AsNoTracking().Where(c => ids.Contains(c.CourseId))
            .OrderBy(c => c.CourseTitle)
            .Select(c => new
            {
                c.CourseId,
                c.CourseTitle,
                Topics = db.CourseTopics.Count(t => t.CourseId == c.CourseId && t.Status == "Active")
            }).ToListAsync();

        var result = new List<object>();
        foreach (var c in courses)
        {
            var mine = records.Where(r => r.CourseId == c.CourseId).ToList();
            var counted = mine.Where(r => AttendanceRules.Counted(r.Status, r.LeaveStatus)).ToList();
            int attended = counted.Count(r => AttendanceRules.Attended(r.Status));
            double percent = Percent(attended, counted.Count);
            result.Add(new
            {
                c.CourseId,
                c.CourseTitle,
                TotalClasses = counted.Count,
                AttendedClasses = attended,
                MissedClasses = counted.Count - attended,
                ExcusedClasses = mine.Count - counted.Count,
                AttendancePercentage = percent,
                LowAttendance = counted.Count >= LowAttendanceMinClasses && percent < LowAttendancePercent,
                TopicsDone = c.Topics - (await db.LeftTopics(studentId, c.CourseId)).Count,
                TopicsTotal = c.Topics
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
        int counted = classes.Count(c => AttendanceRules.Counted(c.AttendanceStatus));

        return new
        {
            group.StudyGroupId,
            group.GroupName,
            group.CourseId,
            group.CourseTitle,
            group.TutorName,
            StudentId = studentId,
            StudentName = studentNames.GetValueOrDefault(studentId, "Student"),
            TotalClasses = counted,
            AttendedClasses = attended,
            MissedClasses = counted - attended,
            AttendancePercentage = Percent(attended, counted),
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

        var classIds = classes.Select(m => m.MakeupClassId).ToList();
        var info = await (
            from m in db.MakeupClasses
            join c in db.Courses on m.CourseId equals c.CourseId
            join t in db.Tutors on m.TutorId equals t.TutorId
            join u in db.Users on t.UserId equals u.UserId
            where classIds.Contains(m.MakeupClassId)
            select new { m.MakeupClassId, GroupName = (string?)m.StudyGroup!.GroupName, c.CourseTitle,
                TutorName = u.FullName, CanBookRoom = t.TeachingMode == "Non-Visiting" })
            .ToDictionaryAsync(x => x.MakeupClassId);

        var rooms = await (
            from b in db.LtRoomBookings
            join r in db.LtRooms on b.LtRoomId equals r.LtRoomId
            where b.ClassDate != null && b.Status != "Cancelled"
                  && db.MakeupClasses.Any(m => classIds.Contains(m.MakeupClassId) && m.TutorId == b.TutorId
                      && m.ClassDate == b.ClassDate && m.StartTime == b.StartTime)
            select new { b.TutorId, b.StudyGroupId, b.StudentId, b.ClassDate, b.StartTime, r.RoomName }).ToListAsync();

        var topicNames = await db.TopicNames(classes.SelectMany(m => m.Topics).Select(t => t.TopicId));
        var studentNames = await db.StudentNames(classes.SelectMany(m => m.Students).Select(s => s.StudentId));

        return classes.Select(m => (object)new
        {
            m.MakeupClassId,
            m.StudyGroupId,
            m.StudentId,
            info[m.MakeupClassId].GroupName,
            m.CourseId,
            info[m.MakeupClassId].CourseTitle,
            info[m.MakeupClassId].TutorName,
            info[m.MakeupClassId].CanBookRoom,
            m.ClassDate,
            m.StartTime,
            m.EndTime,
            m.Status,
            m.Remarks,
            RoomName = rooms.FirstOrDefault(r => r.TutorId == m.TutorId && r.StudyGroupId == m.StudyGroupId && r.StudentId == m.StudentId &&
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