using System.Data;
using System.Security.Claims;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize(Roles = "Admin")]
    public class AdminPaymentsController : ControllerBase
    {
        private readonly HouseofTutorContext db;
        private readonly EarningsService _earnings;
        private readonly NotificationService _notifications;

        public AdminPaymentsController(HouseofTutorContext _db, EarningsService earnings, NotificationService notifications)
        {
            db = _db;
            _earnings = earnings;
            _notifications = notifications;
        }

        [HttpGet("overview")]
        public async Task<IActionResult> Overview()
        {
            var data = await _earnings.LoadAsync(null);
            var totals = EarningsCalculator.Summarise(data.Ledger.Lines);
            var paid = data.Ledger.Transactions.Where(t => t.Status == EarningsCalculator.Paid).ToList();
            var waiting = data.Ledger.Transactions.Where(t => t.Status == EarningsCalculator.Processing).ToList();

            return Ok(new
            {
                // The platform charges no commission, so it has no revenue of its own.
                CommissionEnabled = false,
                PlatformCommission = 0m,
                TotalTutorEarnings = totals.TotalEarnings,
                PendingTutorPayments = totals.Pending,
                CompletedAmount = paid.Sum(t => t.Amount),
                CompletedCount = paid.Count,
                AwaitingConfirmationAmount = waiting.Sum(t => t.Amount),
                AwaitingConfirmationCount = waiting.Count,
                WithdrawalsEnabled = false,
                AdminConfirmationEnabled = await AuditTableExists(),
                Tutors = TutorRows(data).Select(t => new
                {
                    t.TutorId,
                    t.Name,
                    t.Totals.TotalEarnings,
                    t.Received,
                    t.Totals.Pending,
                    t.Totals.CompletedClasses
                })
            });
        }

        [HttpGet("transactions")]
        public async Task<IActionResult> Transactions(DateOnly? from, DateOnly? to, string? status, string? search,
            int page = 1, int pageSize = 30)
        {
            if (from > to) return BadRequest(new { message = "The start date must be on or before the end date." });
            var data = await _earnings.LoadAsync(null);
            var rows = data.Ledger.Transactions
                .Where(t => data.Matches(t, from, to, null, status, search, includeTutor: true))
                .OrderByDescending(t => t.Payment.PaymentDate).ThenByDescending(t => t.Payment.PaymentId).ToList();
            var take = Math.Clamp(pageSize, 1, 100);
            return Ok(new
            {
                TotalCount = rows.Count,
                TotalAmount = rows.Sum(t => t.Amount),
                Items = rows.Skip((Math.Clamp(page, 1, 100_000) - 1) * take).Take(take).Select(data.TransactionDto)
            });
        }

        [HttpGet("report")]
        public async Task<IActionResult> Report(DateOnly? from, DateOnly? to, string format = "pdf")
        {
            if (from > to) return BadRequest(new { message = "The start date must be on or before the end date." });
            format = format.ToLowerInvariant();
            if (format is not ("pdf" or "xlsx")) return BadRequest(new { message = "Format must be pdf or xlsx." });

            var data = await _earnings.LoadAsync(null);
            var tutors = TutorRows(data, from, to).ToList();
            var transactions = data.Ledger.Transactions.Where(t => data.Matches(t, from, to, null, null, null))
                .OrderBy(t => t.Payment.PaymentDate).ToList();

            var report = new FinancialReport("House of Tutor - Platform Payment Report",
                new()
                {
                    ("Reporting period", $"{from?.ToString("yyyy-MM-dd") ?? "Beginning"} to {to?.ToString("yyyy-MM-dd") ?? "Today"}"),
                    ("Generated (PKT)", PakistanTime.Now().ToString("yyyy-MM-dd HH:mm")),
                    ("Currency", "PKR"),
                    ("Total tutor earnings", tutors.Sum(t => t.Totals.TotalEarnings)),
                    ("Received for these classes", tutors.Sum(t => t.Totals.Received)),
                    ("Pending for these classes", tutors.Sum(t => t.Totals.Pending)),
                    ("Platform commission", "Not applicable")
                },
                new()
                {
                    new("Tutors", new[] { "Tutor", "Classes", "Earnings", "Received", "Pending" },
                        tutors.Select(t => new object?[] { t.Name, t.Totals.CompletedClasses, t.Totals.TotalEarnings,
                            t.Totals.Received, t.Totals.Pending }).ToList()),
                    new("Transactions", new[] { "Transaction ID", "Date", "Tutor", "Student", "Subject", "Amount", "Status" },
                        transactions.Select(t => new object?[] { EarningsCalculator.TransactionId(t.Payment.PaymentId),
                            t.Payment.PaymentDate, data.Tutor(t.TutorId), data.Student(t.StudentId),
                            data.Course(t.CourseId), t.Amount, t.Status }).ToList())
                });

            var name = $"platform-payments-{PakistanTime.Today():yyyyMMdd}.{format}";
            return format == "pdf"
                ? File(ReportExporter.Pdf(report), ReportExporter.PdfType, name)
                : File(ReportExporter.Xlsx(report), ReportExporter.XlsxType, name);
        }

        /// <summary>
        /// Marks a submitted payment as completed after the admin has verified that the
        /// money actually arrived. Requires the Payment_Admin_Audit migration.
        /// </summary>
        [HttpPost("transactions/{paymentId:int}/confirm")]
        public async Task<IActionResult> Confirm(int paymentId, [FromBody] ConfirmPaymentDto dto)
        {
            var reference = dto?.ConfirmationReference?.Trim() ?? "";
            var note = dto?.Note?.Trim();
            if (reference.Length is < 4 or > 100)
                return BadRequest(new { message = "Enter the bank or wallet confirmation reference (4-100 characters)." });
            if (note?.Length > 500) return BadRequest(new { message = "The note can be at most 500 characters." });
            if (!int.TryParse(User.FindFirst(ClaimTypes.NameIdentifier)?.Value, out var adminId))
                return Unauthorized(new { message = "Invalid token." });
            if (!await AuditTableExists())
                return Conflict(new { message = "Admin confirmation is disabled until the Payment_Admin_Audit database migration is applied." });

            try
            {
                await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);
                var payment = await db.Payments.FirstOrDefaultAsync(p => p.PaymentId == paymentId);
                if (payment == null) return NotFound(new { message = "Payment not found." });
                var state = EarningsCalculator.PaymentState(payment.PaymentStatus, payment.TutorStatus);
                if (state != EarningsCalculator.Processing)
                    return Conflict(new { message = $"This payment is already {state.ToLower()} and cannot be changed." });
                if (payment.Amount is not > 0)
                    return Conflict(new { message = "This payment has no valid amount." });

                db.PaymentAdminAudits.Add(new PaymentAdminAudit
                {
                    PaymentId = paymentId,
                    AdminUserId = adminId,
                    Action = "Confirmed",
                    PreviousStatus = payment.PaymentStatus,
                    NewStatus = "Accepted",
                    ConfirmationReference = reference,
                    Note = note,
                    CreatedAt = DateTime.UtcNow
                });
                payment.PaymentStatus = "Accepted";
                payment.TutorStatus = "Received";
                payment.ParentStatus = "Paid";
                payment.ReviewedAt = DateTime.UtcNow;

                await db.SaveChangesAsync();
                await transaction.CommitAsync();
            }
            catch (DbUpdateException)
            {
                return Conflict(new { message = "This payment was changed by someone else. Refresh and try again." });
            }

            await _notifications.TryNotifyPaymentConfirmedAsync(paymentId, confirmedBy: "an administrator");
            return Ok(new { success = true, message = "Payment marked as completed." });
        }

        private async Task<bool> AuditTableExists()
        {
            try
            {
                await db.PaymentAdminAudits.AsNoTracking().AnyAsync();
                return true;
            }
            catch (Microsoft.Data.SqlClient.SqlException ex) when (ex.Number == 208) // invalid object name
            {
                return false;
            }
        }

        private static IEnumerable<(int TutorId, string Name, Totals Totals, decimal Received)> TutorRows(
            EarningsData data, DateOnly? from = null, DateOnly? to = null)
        {
            var lines = data.Ledger.Lines
                .Where(l => (from == null || l.ClassDate >= from) && (to == null || l.ClassDate <= to))
                .ToLookup(l => l.TutorId);
            var received = data.Ledger.Transactions.Where(t => t.Status == EarningsCalculator.Paid)
                .ToLookup(t => t.TutorId, t => t.Amount);
            return lines.Select(g => (g.Key, data.Tutor(g.Key), EarningsCalculator.Summarise(g), received[g.Key].Sum()))
                .OrderByDescending(t => t.Item3.TotalEarnings);
        }
    }

    public sealed class ConfirmPaymentDto
    {
        public string? ConfirmationReference { get; set; }
        public string? Note { get; set; }
    }
}
