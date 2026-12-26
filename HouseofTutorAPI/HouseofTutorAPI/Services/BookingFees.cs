using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>The double fee agreed when a class is booked, and what one-to-one make-up classes cost.</summary>
public static class BookingFees
{
    /// <summary>2 when the student is beyond the tutor's normal radius but inside the extended one, otherwise 1.</summary>
    public static decimal ForLocation(Tutor? tutor, Student? student) => ExtendedRadiusPolicy.GetFeeMultiplier(
        ExtendedRadiusPolicy.EvaluateMatch(tutor, student?.Latitude, student?.Longitude));

    /// <summary>The multiplier saved with these classes (the latest one), null if they were booked before it was saved.</summary>
    public static decimal? Agreed(IEnumerable<Request> classes) =>
        classes.Where(c => c.FeeMultiplier != null).MaxBy(c => c.RequestId)?.FeeMultiplier;

    /// <summary>Hourly rate x length; double for a one-to-one booking beyond the radius. Null when the tutor has no rate.</summary>
    public static async Task<decimal?> MakeupPrice(this HouseofTutorContext db, MakeupClass makeup)
    {
        var rate = await db.TutorCourseRates.Where(r => r.TutorId == makeup.TutorId && r.CourseId == makeup.CourseId)
            .Select(r => (decimal?)r.HourlyRate).FirstOrDefaultAsync();
        if (rate == null) return null;

        decimal multiplier = 1m;
        if (makeup.StudentId != null)
        {
            var booked = await db.Requests.AsNoTracking().Where(r => r.TutorId == makeup.TutorId
                && r.StudentId == makeup.StudentId && r.CourseId == makeup.CourseId
                && r.RequestGroupId == makeup.RequestGroupId).ToListAsync();
            multiplier = Agreed(booked) ?? ForLocation(
                await db.Tutors.AsNoTracking().FirstOrDefaultAsync(t => t.TutorId == makeup.TutorId),
                await db.Students.AsNoTracking().FirstOrDefaultAsync(s => s.StudentId == makeup.StudentId));
        }
        return EarningsCalculator.Money(
            rate.Value * multiplier * (decimal)(makeup.EndTime - makeup.StartTime).TotalHours);
    }

    /// <summary>What the held one-to-one make-up classes of these bookings add to the course fee.</summary>
    public static async Task<decimal> OneToOneMakeupFee(this HouseofTutorContext db, int tutorId, int studentId,
        int courseId, IEnumerable<int?> requestGroupIds, CancellationToken ct = default)
    {
        var groups = requestGroupIds.Distinct().ToList();
        return (await db.MakeupClasses.AsNoTracking()
                .Where(m => m.TutorId == tutorId && m.StudentId == studentId && m.CourseId == courseId
                            && m.Status == "Completed" && m.SessionPrice != null)
                .Select(m => new { m.RequestGroupId, m.SessionPrice }).ToListAsync(ct))
            .Where(m => groups.Contains(m.RequestGroupId)).Sum(m => m.SessionPrice!.Value);
    }

    /// <summary>
    /// A make-up held after its course was already finished or left is added to that course fee;
    /// otherwise nothing changes here and the fee is worked out when the course ends.
    /// </summary>
    public static async Task AddToClosedCourseFee(this HouseofTutorContext db, MakeupClass makeup)
    {
        if (makeup.StudentId == null || makeup.SessionPrice == null) return;
        var fee = await db.StudentCourseFees.FirstOrDefaultAsync(f => f.TutorId == makeup.TutorId
            && f.StudentId == makeup.StudentId && f.CourseId == makeup.CourseId);
        if (fee == null) return;

        var plan = await db.RequestCoursePlans.AsNoTracking()
            .Where(p => p.RequestGroupId == makeup.RequestGroupId)
            .OrderByDescending(p => p.CreatedDate).FirstOrDefaultAsync();
        bool closed = plan != null
            ? plan.Status is "Completed" or "Left"
            : !await db.Requests.AnyAsync(r => r.TutorId == makeup.TutorId && r.StudentId == makeup.StudentId
                && r.CourseId == makeup.CourseId && r.RequestGroupId == makeup.RequestGroupId && r.Status == "Accepted");
        if (!closed) return;

        fee.TotalFee += makeup.SessionPrice.Value;
        fee.CreatedDate = DateTime.Now;
    }
}
