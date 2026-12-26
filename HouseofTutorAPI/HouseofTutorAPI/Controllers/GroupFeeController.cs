using System.Data;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

/// <summary>Leaving or ending a study group, the fees that creates, and paying them.</summary>
[ApiController]
[Route("api/[controller]")]
public sealed class GroupFeeController : ControllerBase
{
    private static readonly string[] ImageTypes = { ".jpg", ".jpeg", ".png", ".webp" };
    private readonly HouseofTutorContext db;
    private readonly NotificationService notifications;
    private readonly IWebHostEnvironment environment;
    private readonly ILogger<GroupFeeController> logger;

    public GroupFeeController(HouseofTutorContext db, NotificationService notifications,
        IWebHostEnvironment environment, ILogger<GroupFeeController> logger)
    {
        this.db = db;
        this.notifications = notifications;
        this.environment = environment;
        this.logger = logger;
    }

    private static bool Ended(StudyGroup g) => g.Status is "Completed" or "Cancelled";
    private static string Rupees(decimal amount) => $"Rs. {amount:#,##0.##}";
    private static bool PaysByParent(string? feeResponsibility) => feeResponsibility != "ByMe";

    private async Task<StudyGroup?> OwnGroup(int groupId)
    {
        var tutor = await db.NonVisitingTutor(User);
        return tutor == null
            ? null
            : await db.StudyGroups.FirstOrDefaultAsync(g => g.StudyGroupId == groupId && g.TutorId == tutor.TutorId);
    }

    // ------------------------------------------------------------------ tutor

    [Authorize(Roles = "Tutor")]
    [HttpGet("tutor/groups/{groupId:int}/preview")]
    public async Task<IActionResult> Preview(int groupId)
    {
        var group = await OwnGroup(groupId);
        if (group == null) return NotFound(new { message = "Study group not found." });
        var lines = await db.UnbilledGroupLines(groupId);
        var names = await db.StudentNames(lines.Select(l => l.StudentId));
        return Ok(new
        {
            group.StudyGroupId,
            group.GroupName,
            ended = Ended(group),
            total = lines.Where(l => !l.Disputed).Sum(l => l.Share),
            students = lines.GroupBy(l => l.StudentId).Select(g => new
            {
                studentId = g.Key,
                studentName = names.GetValueOrDefault(g.Key, "Student"),
                sessions = g.Count(l => !l.Disputed),
                amount = g.Where(l => !l.Disputed).Sum(l => l.Share)
            }).OrderBy(s => s.studentName),
            disputed = lines.Where(l => l.Disputed).Select(l => new
            {
                l.AttendanceId,
                studentName = names.GetValueOrDefault(l.StudentId, "Student"),
                l.ClassDate,
                l.StartTime,
                amount = l.Share
            })
        });
    }

    [Authorize(Roles = "Tutor")]
    [HttpPost("tutor/groups/{groupId:int}/end")]
    public async Task<IActionResult> End(int groupId, [FromBody] EndGroupDto dto)
    {
        StudyGroup? group;
        List<int> members;
        var fees = new List<StudyGroupFee>();
        try
        {
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);
            group = await OwnGroup(groupId);
            if (group == null) return NotFound(new { message = "Study group not found." });
            if (Ended(group)) return Conflict(new { message = "This group has already ended." });

            var lines = await db.UnbilledGroupLines(groupId);
            var decisions = (dto.Decisions ?? new()).GroupBy(d => d.AttendanceId).ToDictionary(d => d.Key, d => d.Last().Charge);
            if (lines.Any(l => l.Disputed && !decisions.ContainsKey(l.AttendanceId)))
                return BadRequest(new { message = "Choose Charge or Waive for every record a student rejected." });

            var waived = lines.Where(l => l.Disputed && !decisions[l.AttendanceId]).ToList();
            await db.MarkGroupLines(waived, GroupBilling.Waived);
            foreach (var student in lines.Except(waived).GroupBy(l => l.StudentId))
                fees.Add((await db.BillGroupLines(group, student.Key, student.ToList()))!);

            group.Status = "Completed";
            await CancelUpcoming(groupId, null);
            foreach (var invitation in await db.StudyGroupInvitations
                         .Where(i => i.StudyGroupId == groupId && i.Status == "Pending").ToListAsync())
                invitation.Status = "Rejected";
            members = await db.StudyGroupMembers.Where(m => m.StudyGroupId == groupId && m.Status == "Active")
                .Select(m => m.StudentId).ToListAsync();
            await db.SaveChangesAsync();
            await transaction.CommitAsync();
        }
        catch (Exception ex) when (Collided(ex))
        {
            return Conflict(new { message = "Another change happened at the same time. Please try again." });
        }

        foreach (var studentId in members.Union(fees.Select(f => f.StudentId)))
        {
            var fee = fees.FirstOrDefault(f => f.StudentId == studentId);
            await TellFamily(studentId, fee == null ? "StudyGroupEnded" : "GroupFeeCreated", "Study group ended",
                $"The study group {group.GroupName} has ended."
                + (fee == null ? "" : $" Group fee to pay: {Rupees(fee.Amount)} for {fee.Sessions} class(es)."),
                $"group:end:{groupId}", fee?.GroupFeeId ?? groupId);
        }
        return Ok(new
        {
            message = $"Group ended. {fees.Count} fee(s) created, total {Rupees(fees.Sum(f => f.Amount))}.",
            feesCreated = fees.Count,
            total = fees.Sum(f => f.Amount)
        });
    }

    // ---------------------------------------------------------------- student

    [Authorize(Roles = "Student")]
    [HttpPost("/api/Student/leave-study-group/{groupId:int}")]
    public async Task<IActionResult> Leave(int groupId)
    {
        StudyGroup? group;
        StudyGroupFee? fee;
        int studentId;
        bool disputed;
        try
        {
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);
            studentId = await db.StudentIdOf(User.UserId()) ?? 0;
            group = await db.StudyGroups.FirstOrDefaultAsync(g => g.StudyGroupId == groupId);
            var member = await db.StudyGroupMembers.FirstOrDefaultAsync(m =>
                m.StudyGroupId == groupId && m.StudentId == studentId && m.Status == "Active");
            if (group == null || member == null)
                return NotFound(new { message = "You are not a member of this group." });
            if (Ended(group)) return Conflict(new { message = "This group has already ended." });
            if (group.CreatedByStudentId == studentId)
                return Conflict(new { message = "You created this group and its classes are booked in your name, so you cannot leave it. Ask your tutor to end the group." });

            member.Status = "Left";
            if (group.Status == "Full") group.Status = "Open";
            await CancelUpcoming(groupId, studentId);
            await db.SaveChangesAsync();

            var lines = (await db.UnbilledGroupLines(groupId)).Where(l => l.StudentId == studentId).ToList();
            disputed = lines.Any(l => l.Disputed);
            fee = await db.BillGroupLines(group, studentId, lines.Where(l => !l.Disputed).ToList());
            await transaction.CommitAsync();
        }
        catch (Exception ex) when (Collided(ex))
        {
            return Conflict(new { message = "Another change happened at the same time. Please try again." });
        }

        var stamp = $"{groupId}:{studentId}:{DateTime.UtcNow:yyyyMMddHHmmss}"; // a student can rejoin and leave again
        var name = (await db.StudentNames(new[] { studentId })).GetValueOrDefault(studentId, "A student");
        var tutorUserId = await db.Tutors.Where(t => t.TutorId == group.TutorId).Select(t => t.UserId).FirstOrDefaultAsync();
        await Tell(tutorUserId, "StudyGroupLeft", "Student left a group", $"{name} left the study group {group.GroupName}.",
            $"group:left:{stamp}", "TutorGroupAttendance", groupId);
        if (fee != null)
            await TellFamily(studentId, "GroupFeeCreated", "Study group fee",
                $"Group fee to pay for {group.GroupName}: {Rupees(fee.Amount)} for {fee.Sessions} class(es).",
                $"group:leftfee:{stamp}", fee.GroupFeeId);

        return Ok(new
        {
            message = "You have left the group."
                      + (fee == null ? "" : $" Group fee to pay: {Rupees(fee.Amount)}.")
                      + (disputed ? " Classes you rejected are not charged until your tutor decides." : ""),
            groupFeeId = fee?.GroupFeeId,
            amount = fee?.Amount ?? 0
        });
    }

    private async Task CancelUpcoming(int groupId, int? studentId)
    {
        var today = PakistanTime.Today();
        foreach (var cls in await db.Requests.Where(r => r.StudyGroupId == groupId && r.ClassDate >= today
                         && (studentId == null || r.StudentId == studentId)
                         && (r.Status == "Accepted" || r.Status == "Pending" || r.Status == "Queued")).ToListAsync())
            cls.Status = "Cancelled";
    }

    // --------------------------------------------------------- student, parent

    [Authorize(Roles = "Student,Parent")]
    [HttpGet("mine")]
    public async Task<IActionResult> Mine()
    {
        var students = await MyStudents();
        var ids = students.Keys.ToList();
        var names = await db.StudentNames(ids);

        var fees = await (
            from f in db.StudyGroupFees.AsNoTracking()
            join c in db.Courses on f.CourseId equals c.CourseId
            join t in db.Tutors on f.TutorId equals t.TutorId
            join u in db.Users on t.UserId equals u.UserId
            where ids.Contains(f.StudentId)
            orderby f.CreatedDate descending
            select new { Fee = f, f.StudyGroup.GroupName, c.CourseTitle, TutorName = u.FullName }).ToListAsync();
        var feeIds = fees.Select(x => x.Fee.GroupFeeId).ToList();
        var payments = await db.Payments.AsNoTracking()
            .Where(p => p.GroupFeeId != null && feeIds.Contains(p.GroupFeeId.Value)).ToListAsync();
        var accounts = new Dictionary<int, TutorPaymentAccount?>();
        foreach (var tutorId in fees.Select(x => x.Fee.TutorId).Distinct())
            accounts[tutorId] = await AccountOf(tutorId);

        // Classes of running groups: shown as an estimate, payable when the student leaves or the group ends.
        var running = new List<object>();
        var groups = await (
            from g in db.StudyGroups.AsNoTracking()
            join c in db.Courses on g.CourseId equals c.CourseId
            where g.StudyGroupMembers.Any(m => ids.Contains(m.StudentId))
            select new { g.StudyGroupId, g.GroupName, c.CourseTitle }).ToListAsync();
        foreach (var g in groups)
            foreach (var mine in (await db.UnbilledGroupLines(g.StudyGroupId))
                     .Where(l => ids.Contains(l.StudentId) && !l.Disputed).GroupBy(l => l.StudentId))
                running.Add(new
                {
                    studentId = mine.Key,
                    studentName = names.GetValueOrDefault(mine.Key, "Student"),
                    g.GroupName,
                    g.CourseTitle,
                    sessions = mine.Count(),
                    amount = mine.Sum(l => l.Share)
                });

        return Ok(new
        {
            fees = fees.Select(x =>
            {
                var mine = payments.Where(p => p.GroupFeeId == x.Fee.GroupFeeId).ToList();
                var paid = mine.Where(Accepted).Sum(p => p.Amount ?? 0);
                var account = accounts[x.Fee.TutorId];
                return new
                {
                    x.Fee.GroupFeeId,
                    x.Fee.StudentId,
                    studentName = names.GetValueOrDefault(x.Fee.StudentId, "Student"),
                    x.GroupName,
                    x.CourseTitle,
                    x.TutorName,
                    x.Fee.Sessions,
                    x.Fee.Amount,
                    paid,
                    remaining = x.Fee.Amount - paid,
                    awaiting = mine.Any(Waiting),
                    lastRejection = mine.OrderByDescending(p => p.PaymentId).FirstOrDefault() is { PaymentStatus: "Rejected" } last
                        ? last.RejectionReason : null,
                    canPay = PaysByParent(students[x.Fee.StudentId]) == User.IsInRole("Parent"),
                    x.Fee.CreatedDate,
                    account = account == null ? null : new { account.BankName, account.AccountHolderName, account.AccountNumber }
                };
            }),
            running
        });
    }

    [Authorize(Roles = "Student,Parent")]
    [HttpPost("pay")]
    public async Task<IActionResult> Pay([FromForm] int groupFeeId, [FromForm] decimal amount,
        [FromForm] string? transactionReference, IFormFile? screenshot)
    {
        var students = await MyStudents();
        var fee = await db.StudyGroupFees.AsNoTracking().FirstOrDefaultAsync(f => f.GroupFeeId == groupFeeId);
        if (fee == null || !students.TryGetValue(fee.StudentId, out var responsibility))
            return NotFound(new { message = "Fee not found." });
        if (PaysByParent(responsibility) != User.IsInRole("Parent"))
            return StatusCode(403, new { message = "This fee is paid by the " + (PaysByParent(responsibility) ? "parent." : "student.") });
        if (amount <= 0 || decimal.Round(amount, 2) != amount)
            return BadRequest(new { message = "Enter a valid amount with at most two decimal places." });
        if ((transactionReference?.Trim().Length ?? 0) > 100)
            return BadRequest(new { message = "The transaction reference can be at most 100 characters." });
        var extension = Path.GetExtension(screenshot?.FileName ?? "").ToLowerInvariant();
        if (screenshot == null || screenshot.Length == 0)
            return BadRequest(new { message = "Payment screenshot is required." });
        if (!ImageTypes.Contains(extension) || screenshot.Length > SubmissionStorage.MaxBytes)
            return BadRequest(new { message = "The screenshot must be a .jpg, .jpeg, .png or .webp image of at most 10 MB." });

        var userId = User.UserId()!.Value;
        var account = await AccountOf(fee.TutorId);
        string? savedFile = null;
        var stored = false;
        Payment payment;
        decimal remaining;
        try
        {
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);
            var earlier = await db.Payments.Where(p => p.GroupFeeId == groupFeeId).ToListAsync();
            if (earlier.Any(Waiting))
                return Conflict(new { message = "A payment for this fee is already awaiting tutor verification." });
            remaining = fee.Amount - earlier.Where(Accepted).Sum(p => p.Amount ?? 0);
            if (amount > remaining) return BadRequest(new { message = "Amount exceeds remaining balance." });

            var folder = Path.Combine(environment.WebRootPath ?? Path.Combine(environment.ContentRootPath, "wwwroot"), "PaymentProofs");
            Directory.CreateDirectory(folder);
            var name = $"Payment_GroupFee_{groupFeeId}_User_{userId}_{Guid.NewGuid():N}{extension}";
            savedFile = Path.Combine(folder, name);
            await using (var stream = new FileStream(savedFile, FileMode.CreateNew))
                await screenshot.CopyToAsync(stream);

            payment = new Payment
            {
                GroupFeeId = groupFeeId,
                Amount = amount,
                PaymentType = amount == remaining ? "Full" : "Partial",
                PaymentDate = DateTime.Now,
                ParentStatus = "Sent",
                TutorStatus = "Pending",
                PaymentStatus = "Pending",
                SubmittedByUserId = userId,
                TransactionReference = string.IsNullOrWhiteSpace(transactionReference) ? null : transactionReference.Trim(),
                PaymentProofPath = "/PaymentProofs/" + name,
                AccountId = account?.AccountId,
                PaidToBankName = account?.BankName,
                PaidToAccountHolder = account?.AccountHolderName,
                PaidToAccountNumber = account?.AccountNumber
            };
            db.Payments.Add(payment);
            await db.SaveChangesAsync();
            await transaction.CommitAsync();
            stored = true;
        }
        catch (Exception ex) when (Collided(ex))
        {
            return Conflict(new { message = "Another payment was sent at the same time. Please refresh." });
        }
        finally
        {
            if (!stored && savedFile != null) System.IO.File.Delete(savedFile);
        }

        await notifications.TryNotifyPaymentRecordedAsync(payment.PaymentId);
        return Ok(new { message = "Payment submitted for tutor verification.", payment.PaymentId, remainingAfterPayment = remaining - amount });
    }

    private static bool Accepted(Payment p) => p.PaymentStatus == "Accepted" || p.TutorStatus == "Received";
    private static bool Waiting(Payment p) => p.PaymentStatus == "Pending" && p.TutorStatus == "Pending";

    /// <summary>The students this user may see, with who pays for each.</summary>
    private async Task<Dictionary<int, string?>> MyStudents()
    {
        var userId = User.UserId() ?? 0;
        var parent = User.IsInRole("Parent");
        var children = parent ? await db.ChildIds(userId) : new List<int>();
        return await db.Students.AsNoTracking()
            .Where(s => parent ? children.Contains(s.StudentId) : s.UserId == userId)
            .ToDictionaryAsync(s => s.StudentId, s => s.FeeResponsibility);
    }

    // The account can belong to another tutor row of the same person, as in the course fee payment.
    private async Task<TutorPaymentAccount?> AccountOf(int tutorId) =>
        await (from a in db.TutorPaymentAccounts.AsNoTracking()
               join t in db.Tutors on a.TutorId equals t.TutorId
               where a.IsActive && t.UserId == db.Tutors.Where(x => x.TutorId == tutorId).Select(x => x.UserId).FirstOrDefault()
               orderby a.TutorId == tutorId ? 0 : 1
               select a).FirstOrDefaultAsync();

    private static bool Collided(Exception ex) => ex is DbUpdateException || ex.InnerException is DbUpdateException
        || (ex.InnerException?.Message ?? ex.Message).Contains("deadlock", StringComparison.OrdinalIgnoreCase);

    private async Task TellFamily(int studentId, string type, string title, string message, string key, int actionId)
    {
        await Tell(await db.Students.Where(s => s.StudentId == studentId).Select(s => s.UserId).FirstOrDefaultAsync(),
            type, title, message, key, "StudentGroupFees", actionId);
        var name = (await db.StudentNames(new[] { studentId })).GetValueOrDefault(studentId, "your child");
        foreach (var parentId in await db.ParentUserIds(studentId))
            await Tell(parentId, type, title, $"For {name}: {message}", $"{key}:{studentId}", "ParentGroupFees", actionId);
    }

    private async Task Tell(int? userId, string type, string title, string message, string key, string route, int actionId)
    {
        if (userId == null) return;
        try
        {
            await notifications.CreateAsync(userId.Value, type, title, message, $"{key}:{userId}",
                actionRoute: route, actionId: actionId);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "The study group change was saved but its notification was not.");
        }
    }
}

public sealed class EndGroupDto
{
    public List<DisputeDecision>? Decisions { get; set; }
}

public sealed record DisputeDecision(int AttendanceId, bool Charge);
