using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>Loads the existing class / fee / payment rows and builds the earnings ledger.</summary>
public sealed class EarningsService
{
    private readonly HouseofTutorContext _db;

    public EarningsService(HouseofTutorContext db) => _db = db;

    /// <summary>Tutor.user_id is not unique in the schema, so a user may own several tutor rows.</summary>
    public Task<List<int>> TutorIdsAsync(int userId) =>
        _db.Tutors.AsNoTracking().Where(t => t.UserId == userId).Select(t => t.TutorId).ToListAsync();

    /// <summary>Pass null only from Admin endpoints: it loads every tutor.</summary>
    public async Task<EarningsData> LoadAsync(IReadOnlyCollection<int>? tutorIds)
    {
        var requests = _db.Requests.AsNoTracking().Where(r =>
            r.TutorId != null && r.StudentId != null && r.CourseId != null &&
            (r.Status == "Complete" || r.ParentRequestId != null));
        var feeQuery = _db.StudentCourseFees.AsNoTracking().AsQueryable();
        var rateQuery = _db.TutorCourseRates.AsNoTracking().AsQueryable();
        if (tutorIds != null)
        {
            requests = requests.Where(r => tutorIds.Contains(r.TutorId!.Value));
            feeQuery = feeQuery.Where(f => tutorIds.Contains(f.TutorId));
            rateQuery = rateQuery.Where(r => tutorIds.Contains(r.TutorId));
        }

        var classes = await requests.Select(r => new ClassRecord(r.RequestId, r.TutorId!.Value, r.StudentId!.Value,
            r.CourseId!.Value, r.RequestGroupId, r.ClassDate, r.Time, r.Status, r.ParentRequestId)).ToListAsync();
        var fees = await feeQuery.Select(f => new FeeRecord(f.FeeId, f.TutorId, f.StudentId, f.CourseId,
            f.TotalFee, f.CreatedDate)).ToListAsync();
        var rates = await rateQuery.Select(r => new RateRecord(r.TutorId, r.CourseId, r.HourlyRate)).ToListAsync();

        var paymentRows = await (
            from p in _db.Payments.AsNoTracking()
            join f in feeQuery on p.FeeId equals (int?)f.FeeId
            join a in _db.TutorPaymentAccounts.AsNoTracking() on p.AccountId equals (int?)a.AccountId into accounts
            from a in accounts.DefaultIfEmpty()
            select new { Payment = p, AccountType = a == null ? null : a.AccountType }).ToListAsync();

        var payments = paymentRows.Select(x => new PaymentRecord(
            x.Payment.PaymentId, x.Payment.FeeId!.Value, x.Payment.Amount ?? 0, x.Payment.PaymentDate,
            x.Payment.ReviewedAt is DateTime utc ? ToPakistan(utc) : null,
            x.Payment.PaymentStatus, x.Payment.TutorStatus, x.Payment.PaymentType,
            x.Payment.TransactionReference, Method(x.AccountType), x.Payment.PaidToBankName,
            x.Payment.RejectionReason)).ToList();

        var studentIds = classes.Select(c => c.StudentId).Concat(fees.Select(f => f.StudentId)).Distinct().ToList();
        var courseIds = classes.Select(c => c.CourseId).Concat(fees.Select(f => f.CourseId)).Distinct().ToList();
        var allTutorIds = classes.Select(c => c.TutorId).Concat(fees.Select(f => f.TutorId))
            .Concat(tutorIds ?? Array.Empty<int>()).Distinct().ToList();

        var students = await (from s in _db.Students.AsNoTracking()
                              join u in _db.Users.AsNoTracking() on s.UserId equals (int?)u.UserId
                              where studentIds.Contains(s.StudentId)
                              select new { s.StudentId, u.FullName }).ToListAsync();
        var tutors = await (from t in _db.Tutors.AsNoTracking()
                            join u in _db.Users.AsNoTracking() on t.UserId equals (int?)u.UserId
                            where allTutorIds.Contains(t.TutorId)
                            select new { t.TutorId, u.UserId, u.FullName, u.Email }).ToListAsync();
        var courses = await _db.Courses.AsNoTracking().Where(c => courseIds.Contains(c.CourseId))
            .Select(c => new { c.CourseId, c.CourseTitle }).ToListAsync();

        return new EarningsData(
            EarningsCalculator.Build(classes, fees, payments, rates),
            students.ToDictionary(s => s.StudentId, s => s.FullName ?? "Unknown"),
            courses.ToDictionary(c => c.CourseId, c => c.CourseTitle ?? "Unknown"),
            tutors.ToDictionary(t => t.TutorId, t => new TutorInfo(t.UserId, t.FullName ?? "Unknown", t.Email)));
    }

    private static DateTime ToPakistan(DateTime utc) =>
        DateTime.SpecifyKind(utc, DateTimeKind.Unspecified).AddHours(5);

    private static string Method(string? accountType) => accountType switch
    {
        "Bank" => "Bank transfer",
        "MobileWallet" => "Mobile wallet",
        _ => "Not recorded"
    };
}

public sealed record TutorInfo(int UserId, string Name, string? Email);

public sealed record EarningsData(Ledger Ledger, Dictionary<int, string> Students,
    Dictionary<int, string> Courses, Dictionary<int, TutorInfo> Tutors)
{
    public string Student(int id) => Students.GetValueOrDefault(id, "Unknown");
    public string Course(int id) => Courses.GetValueOrDefault(id, "Unknown");
    public string Tutor(int id) => Tutors.TryGetValue(id, out var t) ? t.Name : "Unknown";

    public object LineDto(EarningLine l) => new
    {
        l.RequestId,
        l.FeeId,
        l.CourseId,
        Subject = Course(l.CourseId),
        Student = Student(l.StudentId),
        l.ClassDate,
        l.ClassTime,
        l.DurationMinutes,
        l.Amount,
        l.PaidAmount,
        PendingAmount = l.Amount - l.PaidAmount,
        l.Status,
        l.PaymentDate,
        l.IsBilled
    };

    public object TransactionDto(Transaction t) => new
    {
        t.Payment.PaymentId,
        TransactionId = EarningsCalculator.TransactionId(t.Payment.PaymentId),
        t.TutorId,
        Tutor = Tutor(t.TutorId),
        Student = Student(t.StudentId),
        t.CourseId,
        Subject = Course(t.CourseId),
        t.FirstClassDate,
        t.LastClassDate,
        GrossAmount = t.Amount,
        Commission = 0m,
        NetAmount = t.Amount,
        PaymentMethod = t.Payment.Method,
        t.Payment.BankName,
        t.Payment.Reference,
        TransactionDate = t.Payment.PaymentDate,
        ConfirmedDate = t.Payment.ReviewedDate,
        t.Payment.PaymentType,
        t.Status,
        t.Payment.RejectionReason
    };

    public bool Matches(Transaction t, DateOnly? from, DateOnly? to, int? courseId, string? status, string? search,
        bool includeTutor = false)
    {
        if (from != null && t.Date < from) return false;
        if (to != null && t.Date > to) return false;
        if (courseId != null && t.CourseId != courseId) return false;
        if (!string.IsNullOrWhiteSpace(status) && !t.Status.Equals(status, StringComparison.OrdinalIgnoreCase)) return false;
        if (string.IsNullOrWhiteSpace(search)) return true;
        var term = search.Trim();
        var haystack = new[]
        {
            EarningsCalculator.TransactionId(t.Payment.PaymentId), t.Payment.Reference,
            includeTutor ? Tutor(t.TutorId) : Student(t.StudentId)
        };
        return haystack.Any(h => h != null && h.Contains(term, StringComparison.OrdinalIgnoreCase));
    }
}
