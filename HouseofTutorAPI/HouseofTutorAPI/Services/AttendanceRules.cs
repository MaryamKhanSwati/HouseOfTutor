using System.Security.Claims;
using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services
{
    /// <summary>A topic a student did not attend when it was taught.</summary>
    public record MissedTopic(
        int StudentId,
        int StudyGroupId,
        int TopicId,
        List<DateOnly> MissedOn,
        // Pending | MakeupScheduled | CompletedInMakeup | AttendedLater
        string State,
        int? MakeupClassId)
    {
        /// <summary>Still needs a make-up class (one may already be booked).</summary>
        public bool IsOutstanding => State is "Pending" or "MakeupScheduled";
    }

    /// <summary>Business rules for attendance, missed topics and make-up classes.</summary>
    public static class AttendanceRules
    {
        public static readonly string[] Statuses = { "Present", "Absent", "Late", "Excused" };

        public static bool Attended(string? status) => status is "Present" or "Late";

        public static string? NormalizeStatus(string? status) =>
            Statuses.FirstOrDefault(s => s.Equals(status?.Trim(), StringComparison.OrdinalIgnoreCase));

        public static int? UserId(this ClaimsPrincipal user) =>
            int.TryParse(user.FindFirst(ClaimTypes.NameIdentifier)?.Value, out var id) ? id : null;

        /// <summary>The logged-in tutor, only if approved and Non-Visiting.</summary>
        public static async Task<Tutor?> NonVisitingTutor(this HouseofTutorContext db, ClaimsPrincipal user)
        {
            var userId = user.UserId();
            var tutor = await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);
            return tutor != null && tutor.TeachingMode == "Non-Visiting" && tutor.Status == "Approved"
                ? tutor
                : null;
        }

        private static string Digits(string? cnic) => (cnic ?? "").Replace("-", "").Trim();

        /// <summary>
        /// Children of a parent: the existing Father CNIC link used by ParentController,
        /// plus any explicit Parent_Student rows.
        /// </summary>
        public static async Task<List<int>> ChildIds(this HouseofTutorContext db, int parentUserId)
        {
            var parent = await db.Users.FirstOrDefaultAsync(u => u.UserId == parentUserId && u.Role == "Parent");
            if (parent == null) return new List<int>();

            var ids = await db.ParentStudents.Where(p => p.ParentUserId == parentUserId)
                .Select(p => p.StudentId).ToListAsync();

            var cnic = Digits(parent.Cnic);
            if (cnic.Length > 0)
            {
                ids.AddRange(await db.Students
                    .Where(s => s.FatherCnic != null && s.FatherCnic.Replace("-", "") == cnic)
                    .Select(s => s.StudentId).ToListAsync());
            }
            return ids.Distinct().ToList();
        }

        public static async Task<List<int>> ParentUserIds(this HouseofTutorContext db, int studentId)
        {
            var ids = await db.ParentStudents.Where(p => p.StudentId == studentId)
                .Select(p => p.ParentUserId).ToListAsync();

            var cnic = Digits(await db.Students.Where(s => s.StudentId == studentId)
                .Select(s => s.FatherCnic).FirstOrDefaultAsync());
            if (cnic.Length > 0)
            {
                ids.AddRange(await db.Users
                    .Where(u => u.Role == "Parent" && u.Cnic != null && u.Cnic.Replace("-", "") == cnic)
                    .Select(u => u.UserId).ToListAsync());
            }
            return ids.Distinct().ToList();
        }

        public static async Task<Dictionary<int, string>> StudentNames(
            this HouseofTutorContext db, IEnumerable<int> studentIds)
        {
            var ids = studentIds.Distinct().ToList();
            return await (from s in db.Students
                          join u in db.Users on s.UserId equals u.UserId
                          where ids.Contains(s.StudentId)
                          select new { s.StudentId, u.FullName })
                .ToDictionaryAsync(x => x.StudentId, x => x.FullName ?? "Student");
        }

        public static async Task<Dictionary<int, string>> TopicNames(
            this HouseofTutorContext db, IEnumerable<int> topicIds)
        {
            var ids = topicIds.Distinct().ToList();
            return await db.CourseTopics.Where(t => ids.Contains(t.TopicId))
                .ToDictionaryAsync(t => t.TopicId, t => t.TopicName);
        }

        /// <summary>
        /// The single definition of "missed topic", worked out from attendance so nothing can
        /// drift out of sync. A student missed a topic if they were Absent/Excused when their
        /// group covered it AND they never attended it in any class or make-up of that course.
        /// </summary>
        public static async Task<List<MissedTopic>> MissedTopics(
            this HouseofTutorContext db, int courseId, ICollection<int> studentIds)
        {
            var ids = studentIds.ToList();

            var groupRows = await (
                from a in db.GroupClassAttendances
                join c in db.GroupClasses on a.GroupClassId equals c.GroupClassId
                join t in db.GroupClassTopics on c.GroupClassId equals t.GroupClassId
                where c.CourseId == courseId && c.Status == "Completed" && ids.Contains(a.StudentId)
                select new { a.StudentId, c.StudyGroupId, t.TopicId, c.ClassDate, a.AttendanceStatus }
            ).ToListAsync();

            var makeupRows = await (
                from s in db.MakeupClassStudents
                join m in db.MakeupClasses on s.MakeupClassId equals m.MakeupClassId
                join t in db.MakeupClassTopics on m.MakeupClassId equals t.MakeupClassId
                where m.CourseId == courseId && m.Status != "Cancelled"
                      && s.InvitationStatus != "Rejected" && ids.Contains(s.StudentId)
                select new { s.StudentId, t.TopicId, m.MakeupClassId, m.Status, s.AttendanceStatus }
            ).ToListAsync();

            var attendedInGroup = groupRows.Where(r => Attended(r.AttendanceStatus))
                .Select(r => (r.StudentId, r.TopicId)).ToHashSet();
            var makeups = makeupRows.ToLookup(r => (r.StudentId, r.TopicId));

            return groupRows
                .Where(r => !Attended(r.AttendanceStatus))
                .GroupBy(r => new { r.StudentId, r.StudyGroupId, r.TopicId })
                .Select(g =>
                {
                    var key = (g.Key.StudentId, g.Key.TopicId);
                    var done = makeups[key].FirstOrDefault(m => m.Status == "Completed" && Attended(m.AttendanceStatus));
                    var booked = makeups[key].FirstOrDefault(m => m.Status == "Scheduled");

                    var (state, makeupId) =
                        done != null ? ("CompletedInMakeup", (int?)done.MakeupClassId)
                        : attendedInGroup.Contains(key) ? ("AttendedLater", (int?)null)
                        : booked != null ? ("MakeupScheduled", (int?)booked.MakeupClassId)
                        : ("Pending", (int?)null);

                    return new MissedTopic(g.Key.StudentId, g.Key.StudyGroupId, g.Key.TopicId,
                        g.Select(r => r.ClassDate).Distinct().OrderBy(d => d).ToList(), state, makeupId);
                })
                .ToList();
        }

        /// <summary>Adds (does not save) a notification for each student and their parents.</summary>
        public static async Task NotifyStudentsAndParents(
            this HouseofTutorContext db, IEnumerable<int> studentIds,
            string type, string title, string message, int makeupClassId)
        {
            var ids = studentIds.Distinct().ToList();
            var students = await (from s in db.Students
                                  join u in db.Users on s.UserId equals u.UserId
                                  where ids.Contains(s.StudentId)
                                  select new { s.StudentId, u.UserId, u.FullName }).ToListAsync();

            void Add(int userId, string text) => db.InAppNotifications.Add(new InAppNotification
            {
                UserId = userId,
                Title = Truncate(title, 150),
                Message = Truncate(text, 500),
                NotificationType = type,
                ReferenceId = makeupClassId,
                IsRead = false,
                CreatedDate = DateTime.Now
            });

            foreach (var student in students)
            {
                Add(student.UserId, message);
                foreach (var parentId in await db.ParentUserIds(student.StudentId))
                    Add(parentId, $"For {student.FullName}: {message}");
            }
        }

        private static string Truncate(string value, int max) =>
            value.Length <= max ? value : value[..(max - 3)] + "...";

        /// <summary>Updates the LT room held for a make-up class (matched on tutor, group, date and time).</summary>
        public static async Task SetRoomBookingStatus(this HouseofTutorContext db, MakeupClass m, string status)
        {
            var bookings = await db.LtRoomBookings.Where(b =>
                b.TutorId == m.TutorId && b.StudyGroupId == m.StudyGroupId &&
                b.ClassDate == m.ClassDate && b.StartTime == m.StartTime && b.Status != "Cancelled")
                .ToListAsync();
            bookings.ForEach(b => b.Status = status);
        }

        /// <summary>
        /// Run after attendance changes are saved: students in a scheduled make-up who no longer
        /// need any of its topics are released and told; an emptied make-up class is cancelled.
        /// </summary>
        public static async Task ReleaseUnneededMakeups(
            this HouseofTutorContext db, int courseId, ICollection<int> studentIds)
        {
            var missed = await db.MissedTopics(courseId, studentIds);
            var needed = missed.Where(m => m.IsOutstanding).Select(m => (m.StudentId, m.TopicId)).ToHashSet();

            var classes = await db.MakeupClasses
                .Include(m => m.Topics).Include(m => m.Students)
                .Where(m => m.CourseId == courseId && m.Status == "Scheduled")
                .ToListAsync();

            foreach (var makeup in classes)
            {
                var released = makeup.Students.Where(s =>
                    s.InvitationStatus != "Rejected" && studentIds.Contains(s.StudentId) &&
                    !makeup.Topics.Any(t => needed.Contains((s.StudentId, t.TopicId)))).ToList();
                if (released.Count == 0) continue;

                foreach (var s in released)
                {
                    s.InvitationStatus = "Rejected";
                    s.Remarks = "No longer required: attendance shows the topics were not missed.";
                }

                if (makeup.Students.All(s => s.InvitationStatus == "Rejected"))
                {
                    makeup.Status = "Cancelled";
                    await db.SetRoomBookingStatus(makeup, "Cancelled");
                }

                await db.NotifyStudentsAndParents(released.Select(s => s.StudentId), "MakeupCancelled",
                    "Make-up class no longer required",
                    $"The make-up class on {makeup.ClassDate:dd MMM yyyy} is no longer required because attendance records were updated.",
                    makeup.MakeupClassId);
            }

            await db.SaveChangesAsync();
        }
    }
}