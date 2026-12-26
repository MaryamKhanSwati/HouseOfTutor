using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>
/// Study group fees. A class costs the tutor's hourly rate x its length, shared equally by the students
/// who attended. Classes without a session price are never charged.
/// </summary>
public static class GroupBilling
{
    public const int Waived = 0; // Group_Class_Attendance.group_fee_id when the tutor decided not to charge

    /// <summary>
    /// One attended class of one student that is not billed yet. Disputed = the student rejected the record.
    /// For a make-up class, AttendanceId is its Makeup_Class_Student row and MakeupClassId is set.
    /// </summary>
    public sealed record Line(int AttendanceId, int StudentId, DateOnly ClassDate, TimeOnly StartTime,
        TimeOnly EndTime, decimal Share, bool Disputed, int? MakeupClassId = null);

    public static decimal Share(decimal price, int attended) =>
        attended == 0 ? 0 : EarningsCalculator.Money(price / attended);

    /// <summary>Null when it cannot be charged: no rate, or the course fee of a student already covers this class.</summary>
    public static async Task<decimal?> GroupSessionPrice(this HouseofTutorContext db, GroupClass cls,
        ICollection<int> studentIds)
    {
        var rate = await db.TutorCourseRates.Where(r => r.TutorId == cls.TutorId && r.CourseId == cls.CourseId)
            .Select(r => (decimal?)r.HourlyRate).FirstOrDefaultAsync();
        if (rate == null) return null;

        var nextDay = cls.ClassDate.AddDays(1).ToDateTime(TimeOnly.MinValue);
        var charged = await db.Requests.AsNoTracking()
            .Where(r => r.TutorId == cls.TutorId && r.CourseId == cls.CourseId && r.ClassDate == cls.ClassDate
                        && r.Status == "Complete" && r.StudentId != null && studentIds.Contains(r.StudentId.Value)
                        && db.StudentCourseFees.Any(f => f.StudentId == r.StudentId && f.TutorId == r.TutorId
                            && f.CourseId == r.CourseId
                            && (f.CreatedDate >= nextDay
                                || db.RequestCoursePlans.Any(p => p.RequestGroupId == r.RequestGroupId
                                    && (p.Status == "Completed" || p.Status == "Left")))))
            .Select(r => r.Time).ToListAsync();
        if (charged.Any(time => Scheduling.TryRange(time, out var start, out _) && start == cls.StartTime)) return null;

        return EarningsCalculator.Money(rate.Value * (decimal)(cls.EndTime - cls.StartTime).TotalHours);
    }

    /// <summary>
    /// Requests that were held as a priced group class of the same student. They are paid through the
    /// group fee and must not be counted in the student's own course fee as well.
    /// </summary>
    public static async Task<HashSet<int>> GroupBilledRequests(this HouseofTutorContext db,
        IReadOnlyCollection<int>? tutorIds, CancellationToken ct = default)
    {
        var rows = await (
            from r in db.Requests.AsNoTracking()
            from a in db.GroupClassAttendances
            where a.StudentId == r.StudentId && a.GroupClass.SessionPrice != null && a.GroupClass.Status == "Completed"
                  && a.GroupClass.TutorId == r.TutorId && a.GroupClass.CourseId == r.CourseId
                  && a.GroupClass.ClassDate == r.ClassDate
                  && (tutorIds == null || tutorIds.Contains(a.GroupClass.TutorId))
            select new { r.RequestId, r.Time, a.GroupClass.StartTime }).ToListAsync(ct);
        return rows.Where(x => Scheduling.TryRange(x.Time, out var start, out _) && start == x.StartTime)
            .Select(x => x.RequestId).ToHashSet();
    }

    public static async Task<List<Line>> UnbilledGroupLines(this HouseofTutorContext db, int studyGroupId)
    {
        var classes = await db.GroupClasses.AsNoTracking().Include(c => c.Attendance)
            .Where(c => c.StudyGroupId == studyGroupId && c.Status == "Completed" && c.SessionPrice != null)
            .OrderBy(c => c.ClassDate).ThenBy(c => c.StartTime).ToListAsync();
        var lines = classes.SelectMany(c =>
        {
            var attended = c.Attendance.Where(a => AttendanceRules.Attended(a.AttendanceStatus)).ToList();
            var share = Share(c.SessionPrice!.Value, attended.Count);
            return attended.Where(a => a.GroupFeeId == null).Select(a => new Line(a.AttendanceId, a.StudentId,
                c.ClassDate, c.StartTime, c.EndTime, share,
                AttendanceRules.NormalizeVerification(a.VerificationStatus) == "Rejected"));
        }).ToList();

        var makeups = await db.MakeupClasses.AsNoTracking().Include(m => m.Students)
            .Where(m => m.StudyGroupId == studyGroupId && m.Status == "Completed" && m.SessionPrice != null)
            .OrderBy(m => m.ClassDate).ThenBy(m => m.StartTime).ToListAsync();
        lines.AddRange(makeups.SelectMany(m =>
        {
            var attended = AttendedMakeup(m);
            var share = Share(m.SessionPrice!.Value, attended.Count);
            return attended.Where(s => s.GroupFeeId == null).Select(s => new Line(s.MakeupStudentId, s.StudentId,
                m.ClassDate, m.StartTime, m.EndTime, share, false, m.MakeupClassId));
        }));
        return lines;
    }

    /// <summary>The students who share the price of a held group make-up class.</summary>
    public static List<MakeupClassStudent> AttendedMakeup(MakeupClass makeup) =>
        makeup.Students.Where(s => s.InvitationStatus != "Rejected"
                                   && AttendanceRules.Attended(s.AttendanceStatus)).ToList();

    /// <summary>Creates one fee for one student's lines. Call inside a transaction.</summary>
    public static async Task<StudyGroupFee?> BillGroupLines(this HouseofTutorContext db, StudyGroup group,
        int studentId, List<Line> lines)
    {
        if (lines.Count == 0) return null;
        var fee = new StudyGroupFee
        {
            StudyGroupId = group.StudyGroupId,
            StudentId = studentId,
            TutorId = group.TutorId!.Value,
            CourseId = group.CourseId,
            Amount = lines.Sum(l => l.Share),
            Sessions = lines.Count,
            CreatedDate = PakistanTime.Now()
        };
        db.StudyGroupFees.Add(fee);
        await db.SaveChangesAsync();
        await db.MarkGroupLines(lines, fee.GroupFeeId);
        return fee;
    }

    public static async Task MarkGroupLines(this HouseofTutorContext db, IEnumerable<Line> lines, int groupFeeId)
    {
        var ids = lines.Where(l => l.MakeupClassId == null).Select(l => l.AttendanceId).ToList();
        foreach (var row in await db.GroupClassAttendances.Where(a => ids.Contains(a.AttendanceId)).ToListAsync())
            row.GroupFeeId = groupFeeId;
        var makeupIds = lines.Where(l => l.MakeupClassId != null).Select(l => l.AttendanceId).ToList();
        foreach (var row in await db.MakeupClassStudents.Where(s => makeupIds.Contains(s.MakeupStudentId)).ToListAsync())
            row.GroupFeeId = groupFeeId;
        await db.SaveChangesAsync();
    }
}
