using System.Text.RegularExpressions;

namespace HouseofTutorAPI.Services;

/// <summary>
/// Pure earnings rules (no database access).
///
/// * A completed class is a Request row with status "Complete" that has not been
///   superseded by a reschedule row (same rule as course billing).
/// * Student_Course_Fee.total_fee is authoritative for billed classes; it is split
///   across them by duration. Completed classes not yet billed are valued at
///   duration x Tutor_Course_Rate.
/// * Payments are recorded per course fee, not per class, so accepted money is
///   applied to the oldest classes first.
/// * The platform takes no commission: net earnings = gross amount.
/// </summary>
public static class EarningsCalculator
{
    public const string Pending = "Pending";
    public const string Processing = "Processing";
    public const string Paid = "Paid";
    public const string Failed = "Failed";

    public static readonly string[] Granularities = { "daily", "weekly", "monthly", "yearly" };

    public static string TransactionId(int paymentId) => $"TXN-{paymentId:D6}";

    /// <summary>Maps the existing payment_status / legacy tutor_status columns.</summary>
    public static string PaymentState(string? paymentStatus, string? tutorStatus)
    {
        if (Is(paymentStatus, "Accepted") || Is(tutorStatus, "Received")) return Paid;
        if (Is(paymentStatus, "Rejected") || Is(tutorStatus, "NotReceived")) return Failed;
        return Processing;
    }

    public static int DurationMinutes(string? timeRange)
    {
        if (string.IsNullOrWhiteSpace(timeRange)) return 0;
        // "Fri, 10:00-11:00 a.m." -> "10:00-11:00 am"
        var text = Regex.Replace(timeRange.Trim(), @"^(mon|tue|wed|thu|fri|sat|sun)[a-z]*[,\s]+", "",
            RegexOptions.IgnoreCase);
        text = Regex.Replace(text, @"([ap])\s*\.\s*m\s*\.?", "$1m", RegexOptions.IgnoreCase);
        text = Regex.Replace(text, @"\s+(to|till)\s+", "-", RegexOptions.IgnoreCase);
        return Scheduling.TryRange(text, out var from, out var to) ? (int)(to - from).TotalMinutes : 0;
    }

    public static Ledger Build(
        IReadOnlyCollection<ClassRecord> classes,
        IReadOnlyCollection<FeeRecord> fees,
        IReadOnlyCollection<PaymentRecord> payments,
        IReadOnlyCollection<RateRecord> rates)
    {
        var superseded = classes.Where(c => c.ParentRequestId != null)
            .Select(c => c.ParentRequestId!.Value).ToHashSet();
        var completed = classes
            .Where(c => Is(c.Status, "Complete") && !superseded.Contains(c.RequestId))
            .ToLookup(c => new Key(c.TutorId, c.StudentId, c.CourseId));
        var feeByKey = fees.ToDictionary(f => new Key(f.TutorId, f.StudentId, f.CourseId));
        var paymentsByFee = payments.ToLookup(p => p.FeeId);
        var rateByKey = rates.GroupBy(r => (r.TutorId, r.CourseId))
            .ToDictionary(g => g.Key, g => g.First().HourlyRate);

        var ledger = new Ledger();
        foreach (var key in completed.Select(g => g.Key).Union(feeByKey.Keys))
        {
            var all = completed[key].OrderBy(c => c.ClassDate).ThenBy(c => c.RequestId).ToList();
            var rate = rateByKey.GetValueOrDefault((key.TutorId, key.CourseId));
            feeByKey.TryGetValue(key, out var fee);
            var lines = new List<EarningLine>();
            var billed = new List<ClassRecord>();

            if (fee != null)
            {
                // Classes held after the fee was written belong to a later series.
                var cutoff = fee.CreatedDate is DateTime d ? DateOnly.FromDateTime(d).AddDays(1) : DateOnly.MaxValue;
                billed = all.Where(c => c.ClassDate == null || c.ClassDate <= cutoff).ToList();
                if (billed.Count == 0) billed = all.ToList();
                if (billed.Count > 0)
                {
                    var group = billed[^1].RequestGroupId;
                    billed = billed.Where(c => c.RequestGroupId == group).ToList();
                }

                if (billed.Count > 0)
                {
                    var amounts = Split(fee.TotalFee, billed.Select(c => DurationMinutes(c.Time)).ToList());
                    for (var i = 0; i < billed.Count; i++)
                        lines.Add(Line(key, fee.FeeId, billed[i], amounts[i], true));
                }
                else if (fee.TotalFee > 0)
                {
                    // Money billed with no completed class rows: shown, but not counted as a class.
                    lines.Add(new EarningLine
                    {
                        TutorId = key.TutorId,
                        StudentId = key.StudentId,
                        CourseId = key.CourseId,
                        FeeId = fee.FeeId,
                        Amount = fee.TotalFee,
                        IsBilled = true,
                        ClassDate = fee.CreatedDate is DateTime fd ? DateOnly.FromDateTime(fd) : null
                    });
                }
            }

            var billedIds = billed.Select(c => c.RequestId).ToHashSet();
            foreach (var c in all.Where(c => !billedIds.Contains(c.RequestId)))
                lines.Add(Line(key, fee?.FeeId, c,
                    c.Price ?? Money(DurationMinutes(c.Time) / 60m * rate * c.FeeMultiplier), false));

            lines = lines.OrderBy(l => l.ClassDate).ThenBy(l => l.RequestId).ToList();
            ledger.Lines.AddRange(lines);
            if (fee != null) Allocate(ledger, key, lines, paymentsByFee[fee.FeeId].ToList());
        }

        foreach (var line in ledger.Lines.Where(l => l.Status == null!)) line.Status = Pending;
        return ledger;
    }

    private static void Allocate(Ledger ledger, Key key, List<EarningLine> lines, List<PaymentRecord> payments)
    {
        var ordered = payments.OrderBy(p => p.PaymentDate).ThenBy(p => p.PaymentId).ToList();
        var transactions = ordered.ToDictionary(p => p.PaymentId, p => new Transaction
        {
            Payment = p,
            TutorId = key.TutorId,
            StudentId = key.StudentId,
            CourseId = key.CourseId,
            Status = PaymentState(p.PaymentStatus, p.TutorStatus),
            Amount = p.Amount
        });

        foreach (var payment in ordered.Where(p => transactions[p.PaymentId].Status == Paid))
        {
            var left = payment.Amount;
            foreach (var line in lines)
            {
                if (left <= 0) break;
                var use = Math.Min(left, line.Amount - line.PaidAmount);
                if (use <= 0) continue;
                line.PaidAmount += use;
                left -= use;
                transactions[payment.PaymentId].Cover(line.ClassDate);
                if (line.PaidAmount >= line.Amount)
                    line.PaymentDate = payment.ReviewedDate ?? payment.PaymentDate;
            }
        }

        // Submitted money awaiting confirmation.
        var waiting = lines.ToDictionary(l => l, l => l.Amount - l.PaidAmount);
        var processing = new Dictionary<EarningLine, decimal>();
        foreach (var payment in ordered.Where(p => transactions[p.PaymentId].Status == Processing))
        {
            var left = payment.Amount;
            foreach (var line in lines)
            {
                if (left <= 0) break;
                var use = Math.Min(left, waiting[line]);
                if (use <= 0) continue;
                waiting[line] -= use;
                processing[line] = processing.GetValueOrDefault(line) + use;
                left -= use;
                transactions[payment.PaymentId].Cover(line.ClassDate);
            }
        }

        // A rejected payment marks classes as Failed only while it is the latest attempt.
        var latest = ordered.LastOrDefault();
        var failedLeft = latest != null && transactions[latest.PaymentId].Status == Failed ? latest.Amount : 0;

        foreach (var line in lines)
        {
            line.ProcessingAmount = processing.GetValueOrDefault(line);
            var outstanding = line.Amount - line.PaidAmount;
            if (line.Amount > 0 && outstanding <= 0) line.Status = Paid;
            else if (outstanding > 0 && line.ProcessingAmount >= outstanding) line.Status = Processing;
            else if (outstanding > 0 && failedLeft > 0)
            {
                line.Status = Failed;
                transactions[latest!.PaymentId].Cover(line.ClassDate);
                failedLeft -= outstanding;
            }
            else line.Status = Pending;
        }

        ledger.Transactions.AddRange(transactions.Values);
    }

    /// <summary>Splits a total by weight to the cent; parts always add up to the total.</summary>
    private static List<decimal> Split(decimal total, List<int> weights)
    {
        if (weights.Sum() == 0) weights = weights.Select(_ => 1).ToList();
        decimal sum = weights.Sum(), running = 0, assigned = 0;
        var parts = new List<decimal>(weights.Count);
        foreach (var weight in weights)
        {
            running += weight;
            var upTo = Money(total * running / sum);
            parts.Add(upTo - assigned);
            assigned = upTo;
        }
        return parts;
    }

    private static EarningLine Line(Key key, int? feeId, ClassRecord c, decimal amount, bool billed) => new()
    {
        TutorId = key.TutorId,
        StudentId = key.StudentId,
        CourseId = key.CourseId,
        FeeId = feeId,
        RequestId = c.RequestId,
        ClassDate = c.ClassDate,
        ClassTime = c.Time,
        DurationMinutes = DurationMinutes(c.Time),
        Amount = amount,
        IsBilled = billed
    };

    /// <summary>Adds the study group classes: one line per attending student and class, paid per group fee.</summary>
    public static void AddGroupClasses(Ledger ledger, IEnumerable<GroupClassRecord> classes, IEnumerable<PaymentRecord> payments)
    {
        var paymentsByFee = payments.ToLookup(p => p.FeeId);
        foreach (var fee in classes.GroupBy(c => (c.TutorId, c.StudentId, c.CourseId, c.GroupFeeId)))
        {
            var lines = fee.OrderBy(c => c.ClassDate).ThenBy(c => c.Time).Select(c => new EarningLine
            {
                TutorId = c.TutorId,
                StudentId = c.StudentId,
                CourseId = c.CourseId,
                GroupFeeId = c.GroupFeeId,
                GroupClassId = c.GroupClassId,
                ClassDate = c.ClassDate,
                ClassTime = c.Time,
                DurationMinutes = DurationMinutes(c.Time),
                Amount = c.Share,
                IsBilled = c.GroupFeeId != null,
                Status = Pending
            }).ToList();
            ledger.Lines.AddRange(lines);
            if (fee.Key.GroupFeeId is int id)
                Allocate(ledger, new Key(fee.Key.TutorId, fee.Key.StudentId, fee.Key.CourseId), lines, paymentsByFee[id].ToList());
        }
    }

    // A group class has one line per student but is one class.
    public static int CountClasses(IEnumerable<EarningLine> lines)
    {
        var list = lines.ToList();
        return list.Count(l => l.RequestId != null)
               + list.Where(l => l.GroupClassId != null).Select(l => l.GroupClassId).Distinct().Count();
    }

    public static Totals Summarise(IEnumerable<EarningLine> lines)
    {
        var list = lines.ToList();
        var classes = list.Where(l => l.RequestId != null || l.GroupClassId != null).ToList();
        var classCount = CountClasses(list);
        var total = list.Sum(l => l.Amount);
        var received = list.Sum(l => l.PaidAmount);
        return new Totals(total, received, total - received, list.Sum(l => l.ProcessingAmount),
            list.Where(l => !l.IsBilled).Sum(l => l.Amount - l.PaidAmount), classCount,
            classCount == 0 ? 0 : Money(classes.Sum(l => l.Amount) / classCount));
    }

    public static DateOnly BucketStart(DateOnly date, string granularity) => granularity switch
    {
        "daily" => date,
        "weekly" => date.AddDays(-(((int)date.DayOfWeek + 6) % 7)),
        "yearly" => new DateOnly(date.Year, 1, 1),
        _ => new DateOnly(date.Year, date.Month, 1)
    };

    private static DateOnly Next(DateOnly start, string granularity) => granularity switch
    {
        "daily" => start.AddDays(1),
        "weekly" => start.AddDays(7),
        "yearly" => start.AddYears(1),
        _ => start.AddMonths(1)
    };

    /// <summary>
    /// Time series with empty periods filled in. Earned / paid / pending are grouped
    /// by class date; "received" is money confirmed within the period.
    /// </summary>
    public static List<Bucket> Series(IEnumerable<EarningLine> lines, IEnumerable<Transaction> transactions,
        string granularity, DateOnly from, DateOnly to)
    {
        var earned = lines.Where(l => l.ClassDate >= from && l.ClassDate <= to)
            .ToLookup(l => BucketStart(l.ClassDate!.Value, granularity));
        var received = transactions.Where(t => t.Status == Paid && t.ReceivedDate >= from && t.ReceivedDate <= to)
            .ToLookup(t => BucketStart(t.ReceivedDate, granularity));
        var buckets = new List<Bucket>();
        for (var start = BucketStart(from, granularity); start <= to && buckets.Count < 400; start = Next(start, granularity))
        {
            var rows = earned[start].ToList();
            var total = rows.Sum(l => l.Amount);
            var paid = rows.Sum(l => l.PaidAmount);
            buckets.Add(new Bucket(start, total, paid, total - paid, received[start].Sum(t => t.Amount),
                CountClasses(rows)));
        }
        return buckets;
    }

    public static decimal Money(decimal value) => decimal.Round(value, 2, MidpointRounding.AwayFromZero);

    private static bool Is(string? value, string expected) =>
        string.Equals(value?.Trim(), expected, StringComparison.OrdinalIgnoreCase);

    private readonly record struct Key(int TutorId, int StudentId, int CourseId);
}

public sealed record ClassRecord(int RequestId, int TutorId, int StudentId, int CourseId, int? RequestGroupId,
    DateOnly? ClassDate, string? Time, string? Status, int? ParentRequestId,
    decimal FeeMultiplier = 1m, decimal? Price = null);

public sealed record GroupClassRecord(int GroupClassId, int TutorId, int StudentId, int CourseId,
    DateOnly ClassDate, string Time, decimal Share, int? GroupFeeId);

public sealed record FeeRecord(int FeeId, int TutorId, int StudentId, int CourseId, decimal TotalFee, DateTime? CreatedDate);

/// <summary>ReviewedDate is already converted to Pakistan time.</summary>
public sealed record PaymentRecord(int PaymentId, int FeeId, decimal Amount, DateTime? PaymentDate,
    DateTime? ReviewedDate, string? PaymentStatus, string? TutorStatus, string? PaymentType = null,
    string? Reference = null, string? Method = null, string? BankName = null, string? RejectionReason = null);

public sealed record RateRecord(int TutorId, int CourseId, decimal HourlyRate);

public sealed class EarningLine
{
    public int TutorId { get; init; }
    public int StudentId { get; init; }
    public int CourseId { get; init; }
    public int? FeeId { get; init; }
    public int? RequestId { get; init; }
    public int? GroupFeeId { get; init; }
    public int? GroupClassId { get; init; }
    public DateOnly? ClassDate { get; init; }
    public string? ClassTime { get; init; }
    public int DurationMinutes { get; init; }
    public decimal Amount { get; init; }
    public bool IsBilled { get; init; }
    public decimal PaidAmount { get; set; }
    public decimal ProcessingAmount { get; set; }
    public string Status { get; set; } = null!;
    public DateTime? PaymentDate { get; set; }
}

public sealed class Transaction
{
    public PaymentRecord Payment { get; init; } = null!;
    public int TutorId { get; init; }
    public int StudentId { get; init; }
    public int CourseId { get; init; }
    public string Status { get; init; } = null!;
    public decimal Amount { get; init; }
    public DateOnly? FirstClassDate { get; private set; }
    public DateOnly? LastClassDate { get; private set; }

    public DateOnly Date => DateOnly.FromDateTime(Payment.PaymentDate ?? DateTime.MinValue);
    public DateOnly ReceivedDate => DateOnly.FromDateTime(Payment.ReviewedDate ?? Payment.PaymentDate ?? DateTime.MinValue);

    public void Cover(DateOnly? date)
    {
        if (date == null) return;
        if (FirstClassDate == null || date < FirstClassDate) FirstClassDate = date;
        if (LastClassDate == null || date > LastClassDate) LastClassDate = date;
    }
}

public sealed class Ledger
{
    public List<EarningLine> Lines { get; } = new();
    public List<Transaction> Transactions { get; } = new();
}

public sealed record Totals(decimal TotalEarnings, decimal Received, decimal Pending, decimal Processing,
    decimal NotYetBilled, int CompletedClasses, decimal AveragePerClass);

public sealed record Bucket(DateOnly Start, decimal Earned, decimal Paid, decimal Pending, decimal Received, int Classes);
