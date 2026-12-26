using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

public record ScheduledClass(int RequestId, DateOnly ClassDate, TimeOnly StartTime, TimeOnly EndTime, string Status);

/// <summary>
/// A study group's classes are the ones the tutor accepted for the student who created the
/// group (same tutor and course). They are read from Request, so later reschedules and
/// cancellations show up without copying anything.
/// </summary>
public static class GroupSchedule
{
    /// <summary>
    /// Classes that are only between a tutor and one student. A running study group uses its creator's
    /// classes as its timetable, so those (and a member's own class in the same slot) are left out.
    /// </summary>
    public static IQueryable<Request> OneToOneClasses(this HouseofTutorContext db)
    {
        var running = db.StudyGroups.Where(g => g.Status != "Cancelled" && g.Status != "Completed");
        return db.Requests.Where(r => r.StudyGroupId == null && !running.Any(g =>
            g.TutorId == r.TutorId && g.CourseId == r.CourseId
            && (g.CreatedByStudentId == r.StudentId
                || (g.StudyGroupMembers.Any(m => m.StudentId == r.StudentId && m.Status == "Active")
                    && db.Requests.Any(c => c.StudentId == g.CreatedByStudentId && c.TutorId == r.TutorId
                        && c.CourseId == r.CourseId && c.ClassDate == r.ClassDate && c.Time == r.Time
                        && (c.Status == "Accepted" || c.Status == "Complete"))))));
    }

    public static async Task<List<ScheduledClass>> ScheduledClasses(this HouseofTutorContext db, StudyGroup group)
    {
        var rows = await db.Requests
            .Where(r => r.TutorId == group.TutorId && r.CourseId == group.CourseId && r.ClassDate != null
                            && (r.Status == "Accepted" || r.Status == "Complete")
                            && (r.StudyGroupId == group.StudyGroupId
                                || (r.StudyGroupId == null && r.StudentId == group.CreatedByStudentId)))
            .AsNoTracking().ToListAsync();

        var classes = new List<ScheduledClass>();
        foreach (var r in rows)
            if (Scheduling.TryRange(r.Time, out var from, out var to))
                classes.Add(new ScheduledClass(r.RequestId, r.ClassDate!.Value, from, to, r.Status!));

        return classes.DistinctBy(c => (c.ClassDate, c.StartTime))
            .OrderBy(c => c.ClassDate).ThenBy(c => c.StartTime).ToList();
    }
}