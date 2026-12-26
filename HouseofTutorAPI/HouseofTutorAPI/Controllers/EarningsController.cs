using System.Security.Claims;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace HouseofTutorAPI.Controllers
{
    /// <summary>
    /// Read-only earnings APIs for the logged-in tutor. The tutor is always taken
    /// from the JWT; no endpoint accepts a tutor id.
    /// </summary>
    [Route("api/[controller]")]
    [ApiController]
    [Authorize(Roles = "Tutor")]
    public class EarningsController : ControllerBase
    {
        private readonly EarningsService _earnings;

        public EarningsController(EarningsService earnings) => _earnings = earnings;

        [HttpGet("summary")]
        public async Task<IActionResult> Summary()
        {
            var data = await Load();
            if (data == null) return TutorNotFound();

            var lines = data.Ledger.Lines;
            var transactions = data.Ledger.Transactions;
            var today = PakistanTime.Today();
            var thisMonth = new DateOnly(today.Year, today.Month, 1);
            var lastMonth = thisMonth.AddMonths(-1);
            decimal Earned(DateOnly start) => lines
                .Where(l => l.ClassDate >= start && l.ClassDate < start.AddMonths(1)).Sum(l => l.Amount);

            var totals = EarningsCalculator.Summarise(lines);
            var confirmed = transactions.Where(t => t.Status == EarningsCalculator.Paid).Sum(t => t.Amount);

            return Ok(new
            {
                totals.TotalEarnings,
                ReceivedPayments = confirmed,
                PendingPayments = totals.Pending,
                ProcessingPayments = totals.Processing,
                totals.NotYetBilled,
                // Confirmed money beyond the classes on record (e.g. an advance).
                ExcessReceived = Math.Max(0, confirmed - totals.Received),
                FailedPayments = transactions.Where(t => t.Status == EarningsCalculator.Failed).Sum(t => t.Amount),
                ThisMonthEarnings = Earned(thisMonth),
                PreviousMonthEarnings = Earned(lastMonth),
                totals.CompletedClasses,
                totals.AveragePerClass,
                CommissionEnabled = false,
                WithdrawalsEnabled = false,
                Subjects = lines.Select(l => l.CourseId).Union(transactions.Select(t => t.CourseId)).Distinct()
                    .Select(id => new { CourseId = id, Name = data.Course(id) }).OrderBy(s => s.Name)
            });
        }

        [HttpGet("breakdown")]
        public async Task<IActionResult> Breakdown(DateOnly? from, DateOnly? to, int? courseId, string? status,
            string? search, int page = 1, int pageSize = 30)
        {
            if (from > to) return InvalidRange();
            var data = await Load();
            if (data == null) return TutorNotFound();

            var rows = data.Ledger.Lines.Where(l =>
                    (from == null || l.ClassDate >= from) && (to == null || l.ClassDate <= to) &&
                    (courseId == null || l.CourseId == courseId) &&
                    (string.IsNullOrWhiteSpace(status) || l.Status.Equals(status, StringComparison.OrdinalIgnoreCase)) &&
                    (string.IsNullOrWhiteSpace(search) || data.Student(l.StudentId).Contains(search.Trim(), StringComparison.OrdinalIgnoreCase)))
                .OrderByDescending(l => l.ClassDate).ThenByDescending(l => l.RequestId).ToList();

            var (skip, take) = Page(page, pageSize);
            return Ok(new
            {
                TotalCount = rows.Count,
                Totals = EarningsCalculator.Summarise(rows),
                BySubject = rows.GroupBy(l => l.CourseId).Select(g => new
                {
                    Subject = data.Course(g.Key),
                    Amount = g.Sum(l => l.Amount),
                    Classes = EarningsCalculator.CountClasses(g)
                }).OrderByDescending(s => s.Amount),
                Items = rows.Skip(skip).Take(take).Select(data.LineDto)
            });
        }

        [HttpGet("transactions")]
        public async Task<IActionResult> Transactions(DateOnly? from, DateOnly? to, int? courseId, string? status,
            string? search, int page = 1, int pageSize = 30)
        {
            if (from > to) return InvalidRange();
            var data = await Load();
            if (data == null) return TutorNotFound();

            var rows = data.Ledger.Transactions.Where(t => data.Matches(t, from, to, courseId, status, search))
                .OrderByDescending(t => t.Payment.PaymentDate).ThenByDescending(t => t.Payment.PaymentId).ToList();
            var (skip, take) = Page(page, pageSize);
            return Ok(new
            {
                TotalCount = rows.Count,
                TotalAmount = rows.Sum(t => t.Amount),
                Items = rows.Skip(skip).Take(take).Select(data.TransactionDto)
            });
        }

        [HttpGet("report")]
        public async Task<IActionResult> Report(DateOnly? from, DateOnly? to, string granularity = "monthly")
        {
            granularity = granularity.ToLowerInvariant();
            if (!EarningsCalculator.Granularities.Contains(granularity))
                return BadRequest(new { message = "Granularity must be daily, weekly, monthly or yearly." });
            var data = await Load();
            if (data == null) return TutorNotFound();

            var end = to ?? PakistanTime.Today();
            var start = from ?? granularity switch
            {
                "daily" => end.AddDays(-29),
                "weekly" => end.AddDays(-7 * 11),
                "yearly" => data.Ledger.Lines.Min(l => l.ClassDate) ?? end,
                _ => new DateOnly(end.Year, end.Month, 1).AddMonths(-11)
            };
            if (start > end) return InvalidRange();

            var series = EarningsCalculator.Series(data.Ledger.Lines, data.Ledger.Transactions, granularity, start, end);
            var inRange = data.Ledger.Lines.Where(l => l.ClassDate >= start && l.ClassDate <= end);
            return Ok(new
            {
                From = start,
                To = end,
                Granularity = granularity,
                Totals = EarningsCalculator.Summarise(inRange),
                Series = series
            });
        }

        /// <summary>Downloadable statement. Without dates it covers all records.</summary>
        [HttpGet("statement")]
        public async Task<IActionResult> Statement(DateOnly? from, DateOnly? to, string format = "pdf")
        {
            if (from > to) return InvalidRange();
            format = format.ToLowerInvariant();
            if (format is not ("pdf" or "xlsx")) return BadRequest(new { message = "Format must be pdf or xlsx." });
            var data = await Load();
            if (data == null) return TutorNotFound();

            var lines = data.Ledger.Lines
                .Where(l => (from == null || l.ClassDate >= from) && (to == null || l.ClassDate <= to))
                .OrderBy(l => l.ClassDate).ToList();
            var transactions = data.Ledger.Transactions.Where(t => data.Matches(t, from, to, null, null, null))
                .OrderBy(t => t.Payment.PaymentDate).ToList();
            var totals = EarningsCalculator.Summarise(lines);
            var tutor = data.Tutors.Values.FirstOrDefault(t => t.UserId == UserId());

            var report = new FinancialReport("House of Tutor - Tutor Financial Report",
                new()
                {
                    ("Tutor", tutor?.Name), ("Email", tutor?.Email),
                    ("Reporting period", $"{from?.ToString("yyyy-MM-dd") ?? "Beginning"} to {to?.ToString("yyyy-MM-dd") ?? "Today"}"),
                    ("Generated (PKT)", PakistanTime.Now().ToString("yyyy-MM-dd HH:mm")),
                    ("Currency", "PKR"),
                    ("Total earnings (classes)", totals.TotalEarnings),
                    ("Received for these classes", totals.Received),
                    ("Pending for these classes", totals.Pending),
                    ("Payments confirmed in period", data.Ledger.Transactions
                        .Where(t => t.Status == EarningsCalculator.Paid && (from == null || t.ReceivedDate >= from) && (to == null || t.ReceivedDate <= to))
                        .Sum(t => t.Amount)),
                    ("Platform commission", "Not applicable"),
                    ("Net earnings", totals.TotalEarnings),
                    ("Completed classes", totals.CompletedClasses)
                },
                new()
                {
                    new("Class earnings",
                        new[] { "Class date", "Student", "Subject", "Minutes", "Amount", "Paid", "Status", "Paid on" },
                        lines.Select(l => new object?[] { l.ClassDate, data.Student(l.StudentId), data.Course(l.CourseId),
                            l.DurationMinutes, l.Amount, l.PaidAmount, l.Status, l.PaymentDate }).ToList()),
                    new("Transactions",
                        new[] { "Transaction ID", "Date", "Student", "Subject", "Gross", "Net", "Method", "Status" },
                        transactions.Select(t => new object?[] { EarningsCalculator.TransactionId(t.Payment.PaymentId),
                            t.Payment.PaymentDate, data.Student(t.StudentId), data.Course(t.CourseId), t.Amount, t.Amount,
                            t.Payment.Method, t.Status }).ToList())
                });

            var name = $"earnings-{PakistanTime.Today():yyyyMMdd}.{format}";
            return format == "pdf"
                ? File(ReportExporter.Pdf(report), ReportExporter.PdfType, name)
                : File(ReportExporter.Xlsx(report), ReportExporter.XlsxType, name);
        }

        private int? UserId() =>
            int.TryParse(User.FindFirst(ClaimTypes.NameIdentifier)?.Value, out var id) ? id : null;

        private async Task<EarningsData?> Load()
        {
            if (UserId() is not int userId) return null;
            var tutorIds = await _earnings.TutorIdsAsync(userId);
            return tutorIds.Count == 0 ? null : await _earnings.LoadAsync(tutorIds);
        }

        private static (int Skip, int Take) Page(int page, int pageSize)
        {
            var take = Math.Clamp(pageSize, 1, 100);
            return ((Math.Clamp(page, 1, 100_000) - 1) * take, take);
        }

        private IActionResult TutorNotFound() => NotFound(new { message = "Tutor not found." });

        private IActionResult InvalidRange() =>
            BadRequest(new { message = "The start date must be on or before the end date." });
    }
}
