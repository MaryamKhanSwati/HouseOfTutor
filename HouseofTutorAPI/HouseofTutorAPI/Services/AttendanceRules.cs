using System.Security.Claims;
using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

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
public record LeftTopic(int TopicId, string TopicName, string State, List<DateOnly> MissedOn, int? MakeupClassId);

public static class AttendanceRules
{
    public static readonly string[] Statuses = { "Present", "Absent", "Late", "Excused" };

    public static bool Attended(string? status) => status is "Present" or "Late";

    /// <summary>False for classes left out of the attendance percentage: excused, or absent on approved leave.</summary>
    public static bool Counted(string? status, string? leaveStatus = null) =>
        status != "Excused" && !(status == "Absent" && leaveStatus == "Approved");

    public static string? NormalizeStatus(string? status) =>
        Statuses.FirstOrDefault(s => s.Equals(status?.Trim(), StringComparison.OrdinalIgnoreCase));

    public static readonly string[] VerificationStatuses = { "Pending", "Accepted", "Rejected" };

    public const int RejectionReasonMinLength = 5;
    public const int RejectionReasonMaxLength = 500;

    /// <summary>Pending, Accepted or Rejected. Anything missing or unknown is Pending.</summary>
    public static string NormalizeVerification(string? status) =>
        VerificationStatuses.FirstOrDefault(s => s.Equals(status?.Trim(), StringComparison.OrdinalIgnoreCase))
        ?? "Pending";

    public static int? UserId(this ClaimsPrincipal user) =>
        int.TryParse(user.FindFirst(ClaimTypes.NameIdentifier)?.Value, out var id) ? id : null;

    /// <summary>The logged-in tutor, only if approved and Non-Visiting.</summary>
    public static async Task<Tutor?> NonVisitingTutor(this HouseofTutorContext db, ClaimsPrincipal user)
    {
        var userId = user.UserId();
        if (userId == null) return null;
        var tutor = await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);
        return tutor != null && tutor.TeachingMode == "Non-Visiting"
            && (tutor.Status == "Approved" || tutor.Status == "Active")
            ? tutor
            : null;
    }

    /// <summary>The logged-in tutor, Visiting or Non-Visiting, only if approved.</summary>
    public static async Task<Tutor?> ApprovedTutor(this HouseofTutorContext db, ClaimsPrincipal user)
    {
        var userId = user.UserId();
        return userId == null
            ? null
            : await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId
                && (t.Status == "Approved" || t.Status == "Active"));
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

        var ids = await db.ParentStudents.Where(p => p.ParentUserId == parentUserId && p.Status == "Active")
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
        var ids = await db.ParentStudents.Where(p => p.StudentId == studentId && p.Status == "Active")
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

    /// <summary>
    /// Active topics of the course the student has not attended yet in any class.
    /// State: Missed (taught while absent) | NotTaught | MakeupScheduled.
    /// </summary>
    public static async Task<List<LeftTopic>> LeftTopics(this HouseofTutorContext db, int studentId, int courseId)
    {
        var topics = await db.CourseTopics.AsNoTracking()
            .Where(t => t.CourseId == courseId && t.Status == "Active")
            .OrderBy(t => t.TopicOrder).ThenBy(t => t.TopicId)
            .Select(t => new { t.TopicId, t.TopicName }).ToListAsync();

        var taught = await (
            from a in db.IndividualClassAttendances
            join t in db.IndividualClassTopics on a.IndividualAttendanceId equals t.IndividualAttendanceId
            where a.StudentId == studentId && a.CourseId == courseId
            select new { t.TopicId, a.ClassDate, a.AttendanceStatus }).ToListAsync();
        taught.AddRange(await (
            from a in db.GroupClassAttendances
            join c in db.GroupClasses on a.GroupClassId equals c.GroupClassId
            join t in db.GroupClassTopics on c.GroupClassId equals t.GroupClassId
            where a.StudentId == studentId && c.CourseId == courseId && c.Status == "Completed"
            select new { t.TopicId, c.ClassDate, a.AttendanceStatus }).ToListAsync());

        var makeups = await (
            from s in db.MakeupClassStudents
            join m in db.MakeupClasses on s.MakeupClassId equals m.MakeupClassId
            join t in db.MakeupClassTopics on m.MakeupClassId equals t.MakeupClassId
            where s.StudentId == studentId && m.CourseId == courseId && m.Status != "Cancelled"
                  && s.InvitationStatus != "Rejected"
            select new { t.TopicId, m.MakeupClassId, m.Status, s.AttendanceStatus }).ToListAsync();

        var attended = taught.Where(t => Attended(t.AttendanceStatus)).Select(t => t.TopicId)
            .Concat(makeups.Where(m => m.Status == "Completed" && Attended(m.AttendanceStatus)).Select(m => m.TopicId))
            .ToHashSet();

        return topics.Where(t => !attended.Contains(t.TopicId)).Select(t =>
        {
            var missedOn = taught.Where(x => x.TopicId == t.TopicId).Select(x => x.ClassDate)
                .Distinct().OrderBy(d => d).ToList();
            var booked = makeups.FirstOrDefault(m => m.TopicId == t.TopicId && m.Status == "Scheduled");
            return new LeftTopic(t.TopicId, t.TopicName,
                booked != null ? "MakeupScheduled" : missedOn.Count > 0 ? "Missed" : "NotTaught",
                missedOn, booked?.MakeupClassId);
        }).ToList();
    }

    /// <summary>
    /// Adds (does not save) an in-app notification for each student and their parents.
    /// ActionRoute/ActionId point the app at the make-up class; the class id is not a
    /// Request row, so it cannot go in RelatedClassId (which is a Request foreign key).
    /// </summary>
    public static async Task NotifyStudentsAndParents(
        this HouseofTutorContext db, IEnumerable<int> studentIds,
        string type, string title, string message, int makeupClassId, string? stamp = null)
    {
        var ids = studentIds.Distinct().ToList();
        var students = await (from s in db.Students
                              join u in db.Users on s.UserId equals u.UserId
                              where ids.Contains(s.StudentId)
                              select new { s.StudentId, u.UserId, u.FullName }).ToListAsync();

        void Add(int userId, string text)
        {
            string dedupeKey = $"makeup:{type.ToLowerInvariant()}:{makeupClassId}:{userId}"
                               + (stamp == null ? "" : ":" + stamp); // for changes that can happen more than once
            if (db.Notifications.Any(n => n.UserId == userId && n.DedupeKey == dedupeKey)) return;

            db.Notifications.Add(new Notification
            {
                UserId = userId,
                Title = Truncate(title, 150),
                Message = Truncate(text, 500),
                NotificationType = type,
                RelatedClassId = null,
                IsRead = false,
                CreatedAt = DateTime.UtcNow,
                DedupeKey = dedupeKey,
                ActionRoute = "MakeupDetail",
                ActionId = makeupClassId
            });
        }

        foreach (var student in students)
        {
            Add(student.UserId, message);
            foreach (var parentId in await db.ParentUserIds(student.StudentId))
                Add(parentId, $"For {student.FullName}: {message}");
        }
    }

    private static string Truncate(string value, int max) =>
        value.Length <= max ? value : value[..(max - 3)] + "...";

    /// <summary>The LT room bookings held for a make-up class (matched on tutor, group, date and time).</summary>
    public static Task<List<LtRoomBooking>> RoomBookings(this HouseofTutorContext db, MakeupClass m) =>
        db.LtRoomBookings.Where(b =>
                b.TutorId == m.TutorId && b.StudyGroupId == m.StudyGroupId &&
                b.StudentId == m.StudentId &&
                b.ClassDate == m.ClassDate && b.StartTime == m.StartTime && b.Status != "Cancelled")
            .ToListAsync();

    public static async Task SetRoomBookingStatus(this HouseofTutorContext db, MakeupClass m, string status) =>
        (await db.RoomBookings(m)).ForEach(b => b.Status = status);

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
            // One-to-one make-ups also cover topics never taught, so they are only cancelled by the tutor.
            .Where(m => m.CourseId == courseId && m.Status == "Scheduled" && m.StudyGroupId != null)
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