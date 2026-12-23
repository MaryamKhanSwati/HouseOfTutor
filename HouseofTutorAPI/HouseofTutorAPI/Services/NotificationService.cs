using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>SQL-backed in-app notification writer and recipient resolver. This never sends OS/push notifications.</summary>
public sealed class NotificationService
{
    private readonly HouseofTutorContext _db;
    private readonly ILogger<NotificationService> _logger;

    public NotificationService(HouseofTutorContext db, ILogger<NotificationService> logger)
    {
        _db = db;
        _logger = logger;
    }

    // Event writes happen after the business operation commits. A notification outage must not turn an already-successful API operation into a client-visible failure.
    public Task TryNotifyNewTutorRequestAsync(int requestId, CancellationToken ct = default) => Safe(() => NotifyNewTutorRequestAsync(requestId, ct));
    public Task TryNotifyRequestDecisionAsync(int requestId, bool accepted, CancellationToken ct = default) => Safe(() => NotifyRequestDecisionAsync(requestId, accepted, ct));
    public Task TryNotifyClassRescheduledAsync(int requestId, CancellationToken ct = default) => Safe(() => NotifyClassRescheduledAsync(requestId, ct));
    public Task TryNotifyPaymentRecordedAsync(int paymentId, CancellationToken ct = default) => Safe(() => NotifyPaymentRecordedAsync(paymentId, ct));
    public Task TryNotifyPaymentConfirmedAsync(int paymentId, CancellationToken ct = default, string confirmedBy = "the tutor") => Safe(() => NotifyPaymentConfirmedAsync(paymentId, ct, confirmedBy));
    public Task TryNotifyEarningAddedAsync(int requestId, CancellationToken ct = default) => Safe(() => NotifyEarningAddedAsync(requestId, ct));
    public Task TryNotifyPaymentRejectedAsync(int paymentId, string? rejectionReason, CancellationToken ct = default) => Safe(() => NotifyPaymentRejectedAsync(paymentId, rejectionReason, ct));

    private async Task Safe(Func<Task> write)
    {
        try { await write(); }
        catch (Exception ex) { _logger.LogError(ex, "Could not persist an in-app notification; business operation remains successful."); }
    }

    public async Task CreateAsync(int userId, string type, string title, string message,
        string dedupeKey, int? requestId = null, int? paymentId = null, int? classId = null,
        string? actionRoute = null, int? actionId = null, CancellationToken ct = default)
    {
        if (userId <= 0 || string.IsNullOrWhiteSpace(dedupeKey)) return;
        if (await _db.Notifications.AnyAsync(n => n.UserId == userId && n.DedupeKey == dedupeKey, ct)) return;

        _db.Notifications.Add(new Notification
        {
            UserId = userId,
            NotificationType = type,
            Title = title,
            Message = message,
            RelatedRequestId = requestId,
            RelatedPaymentId = paymentId,
            RelatedClassId = classId,
            IsRead = false,
            CreatedAt = DateTime.UtcNow,
            DedupeKey = dedupeKey,
            ActionRoute = actionRoute,
            ActionId = actionId
        });

        try
        {
            await _db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException ex) when (IsUniqueViolation(ex))
        {
            // Unique index is the final concurrency guard against duplicate event creation.
            foreach (var entry in _db.ChangeTracker.Entries<Notification>().Where(e => e.State == EntityState.Added).ToList())
                entry.State = EntityState.Detached;
            _logger.LogDebug("Duplicate notification event suppressed: {DedupeKey}", dedupeKey);
        }
        catch
        {
            foreach (var entry in _db.ChangeTracker.Entries<Notification>().Where(e => e.State == EntityState.Added).ToList())
                entry.State = EntityState.Detached;
            throw;
        }
    }

    public async Task NotifyNewTutorRequestAsync(int requestId, CancellationToken ct = default)
    {
        var data = await _db.Requests.AsNoTracking().Where(r => r.RequestId == requestId)
            .Select(r => new { r.RequestId, r.TutorId, TutorUserId = r.Tutor!.UserId, Course = r.Course!.CourseTitle })
            .FirstOrDefaultAsync(ct);
        if (data?.TutorUserId is int userId)
            await CreateAsync(userId, "NewTutorRequest", "New tutor request",
                $"A student sent you a new request for {data.Course ?? "a class"}.",
                $"request:new:{data.RequestId}:{userId}", requestId: data.RequestId,
                actionRoute: "TutorStudentRequest", actionId: data.RequestId, ct: ct);
    }

    public async Task NotifyRequestDecisionAsync(int requestId, bool accepted, CancellationToken ct = default)
    {
        var data = await _db.Requests.AsNoTracking().Where(r => r.RequestId == requestId)
            .Select(r => new { r.RequestId, r.StudentId, StudentUserId = r.Student!.UserId, Course = r.Course!.CourseTitle })
            .FirstOrDefaultAsync(ct);
        if (data?.StudentUserId is not int userId) return;
        var type = accepted ? "RequestAccepted" : "RequestRejected";
        var outcome = accepted ? "accepted" : "rejected";
        await CreateAsync(userId, type, accepted ? "Request accepted" : "Request rejected",
            $"Your request for {data.Course ?? "a class"} was {outcome} by the tutor.",
            $"request:{outcome}:{data.RequestId}:{userId}", requestId: data.RequestId,
            actionRoute: "StudentAllClasses", actionId: data.RequestId, ct: ct);
    }

    public async Task NotifyClassRescheduledAsync(int requestId, CancellationToken ct = default)
    {
        var data = await _db.Requests.AsNoTracking().Where(r => r.RequestId == requestId)
            .Select(r => new {
                r.RequestId,
                r.StudentId,
                r.TutorId,
                StudentUserId = r.Student!.UserId,
                TutorUserId = r.Tutor!.UserId,
                r.ClassDate,
                r.Time
            })
            .FirstOrDefaultAsync(ct);
        if (data == null) return;
        var time = data.ClassDate?.ToString("yyyy-MM-dd") + (string.IsNullOrWhiteSpace(data.Time) ? "" : $" at {data.Time}");
        if (data.StudentUserId is int studentUser)
            await CreateAsync(studentUser, "ClassRescheduled", "Class rescheduled",
                $"Your class schedule changed to {time ?? "a new time"}.", $"class:rescheduled:{requestId}:{studentUser}",
                requestId: requestId, classId: requestId, actionRoute: "StudentAllClasses", actionId: requestId, ct: ct);
        if (data.TutorUserId is int tutorUser)
            await CreateAsync(tutorUser, "ClassRescheduled", "Class rescheduled",
                $"A class schedule changed to {time ?? "a new time"}.", $"class:rescheduled:{requestId}:{tutorUser}",
                requestId: requestId, classId: requestId, actionRoute: "TutorAllClasses", actionId: requestId, ct: ct);
    }

    public async Task NotifyPaymentRecordedAsync(int paymentId, CancellationToken ct = default)
    {
        var p = await GetPaymentRecipientsAsync(paymentId, ct);
        if (p == null) return;
        if (p.TutorUserId is int tutorUser)
            await CreateAsync(tutorUser, "PaymentRecorded", "Payment submitted",
                $"A payment of {p.Amount:C} was recorded and is awaiting confirmation.", $"payment:recorded:{paymentId}:{tutorUser}",
                paymentId: paymentId, actionRoute: "PaymentScreen", actionId: paymentId, ct: ct);
        var payer = p.ParentUserId ?? p.StudentUserId;
        if (payer is int payerUser)
            await CreateAsync(payerUser, "PaymentRecorded", "Payment recorded",
                $"Your payment of {p.Amount:C} was submitted successfully.", $"payment:recorded:{paymentId}:{payerUser}",
                paymentId: paymentId, actionRoute: p.ParentUserId == payerUser ? "ParentChildFee" : "StudentFee",
                actionId: p.ParentUserId == payerUser ? p.StudentId : paymentId, ct: ct);
    }

    public async Task NotifyPaymentConfirmedAsync(int paymentId, CancellationToken ct = default, string confirmedBy = "the tutor")
    {
        var p = await GetPaymentRecipientsAsync(paymentId, ct);
        if (p == null) return;
        var recipients = new[] { p.StudentUserId, p.ParentUserId, p.TutorUserId }.Where(x => x.HasValue).Select(x => x!.Value).Distinct();
        foreach (var userId in recipients)
        {
            var route = userId == p.TutorUserId ? "PaymentScreen" : userId == p.ParentUserId ? "ParentChildFee" : "StudentFee";
            var actionId = route == "ParentChildFee" ? p.StudentId : paymentId;
            await CreateAsync(userId, "PaymentConfirmed", "Payment confirmed",
                $"A payment of {p.Amount:C} has been confirmed by {confirmedBy}.", $"payment:confirmed:{paymentId}:{userId}",
                paymentId: paymentId, actionRoute: route, actionId: actionId, ct: ct);
        }
    }

    public async Task NotifyPaymentRejectedAsync(int paymentId, string? rejectionReason, CancellationToken ct = default)
    {
        var p = await GetPaymentRecipientsAsync(paymentId, ct);
        if (p == null) return;
        var reason = string.IsNullOrWhiteSpace(rejectionReason) ? "Please contact your tutor." : rejectionReason.Trim();
        var recipients = new[] { p.StudentUserId, p.ParentUserId }.Where(x => x.HasValue).Select(x => x!.Value).Distinct();
        foreach (var userId in recipients)
        {
            var isParent = userId == p.ParentUserId;
            await CreateAsync(userId, "PaymentRejected", "Payment rejected",
                $"A payment of {p.Amount:C} was rejected by the tutor. Reason: {reason} You can submit corrected payment proof.",
                $"payment:rejected:{paymentId}:{userId}",
                paymentId: paymentId,
                actionRoute: isParent ? "ParentChildFee" : "StudentFee",
                actionId: isParent ? p.StudentId : paymentId, ct: ct);
        }
        if (p.TutorUserId is int tutorUser)
            await CreateAsync(tutorUser, "PaymentRejected", "Payment failed",
                $"A payment of {p.Amount:C} was marked as not received. Reason: {reason}",
                $"payment:failed:{paymentId}:{tutorUser}",
                paymentId: paymentId, actionRoute: "PaymentScreen", actionId: paymentId, ct: ct);
    }

    /// <summary>A completed class adds money to the tutor's pending balance.</summary>
    public async Task NotifyEarningAddedAsync(int requestId, CancellationToken ct = default)
    {
        var data = await _db.Requests.AsNoTracking().Where(r => r.RequestId == requestId && r.Status == "Complete")
            .Select(r => new { r.TutorId, r.CourseId, r.Time, TutorUserId = r.Tutor!.UserId, Course = r.Course!.CourseTitle })
            .FirstOrDefaultAsync(ct);
        if (data?.TutorUserId is not int userId) return;
        var rate = await _db.TutorCourseRates.AsNoTracking()
            .Where(r => r.TutorId == data.TutorId && r.CourseId == data.CourseId)
            .Select(r => (decimal?)r.HourlyRate).FirstOrDefaultAsync(ct);
        var amount = EarningsCalculator.Money(EarningsCalculator.DurationMinutes(data.Time) / 60m * (rate ?? 0));
        if (amount <= 0) return;
        // The notification type CHECK constraint is reused to avoid a schema change.
        await CreateAsync(userId, "PaymentRecorded", "Added to pending balance",
            $"Rs {amount:N0} for a completed {data.Course ?? "course"} class was added to your pending balance.",
            $"earning:class:{requestId}:{userId}", classId: requestId,
            actionRoute: "TutorEarnings", actionId: requestId, ct: ct);
    }

    private async Task<PaymentRecipients?> GetPaymentRecipientsAsync(int paymentId, CancellationToken ct)
    {
        var p = await (from payment in _db.Payments.AsNoTracking()
                       join fee in _db.StudentCourseFees.AsNoTracking() on payment.FeeId equals fee.FeeId
                       join student in _db.Students.AsNoTracking() on fee.StudentId equals student.StudentId
                       join tutor in _db.Tutors.AsNoTracking() on fee.TutorId equals tutor.TutorId
                       where payment.PaymentId == paymentId
                       select new
                       {
                           payment.Amount,
                           StudentId = (int?)student.StudentId,
                           StudentUserId = student.UserId,
                           TutorUserId = tutor.UserId,
                           student.FatherCnic,
                           fee.FeeResponsibility
                       }).FirstOrDefaultAsync(ct);
        if (p == null) return null;
        int? parentId = null;
        var parentResponsible =
            string.Equals(p.FeeResponsibility, "Parent", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(p.FeeResponsibility, "ByParent", StringComparison.OrdinalIgnoreCase);
        if (parentResponsible)
        {
            if (!string.IsNullOrWhiteSpace(p.FatherCnic))
                parentId = await _db.Users.AsNoTracking().Where(u => u.Role == "Parent" && u.Cnic == p.FatherCnic)
                    .Select(u => (int?)u.UserId).FirstOrDefaultAsync(ct);

            // Fallback: explicit Parent_Student link (used when CNIC is unavailable).
            if (parentId == null && p.StudentId.HasValue)
                parentId = await _db.ParentStudents.AsNoTracking()
                    .Where(ps => ps.StudentId == p.StudentId && ps.Status == "Active")
                    .Select(ps => (int?)ps.ParentUserId).FirstOrDefaultAsync(ct);
        }
        return new PaymentRecipients(p.Amount ?? 0, p.StudentId, p.StudentUserId, p.TutorUserId, parentId);
    }

    private static bool IsUniqueViolation(Exception ex)
    {
        while (ex != null)
        {
            if (ex is Microsoft.Data.SqlClient.SqlException sql && (sql.Number == 2601 || sql.Number == 2627)) return true;
            ex = ex.InnerException!;
        }
        return false;
    }

    private sealed record PaymentRecipients(decimal Amount, int? StudentId, int? StudentUserId, int? TutorUserId, int? ParentUserId);
}










































//using HouseofTutorAPI.Models;
//using Microsoft.EntityFrameworkCore;

//namespace HouseofTutorAPI.Services;

///// <summary>SQL-backed in-app notification writer and recipient resolver. This never sends OS/push notifications.</summary>
//public sealed class NotificationService
//{
//    private readonly HouseofTutorContext _db;
//    private readonly ILogger<NotificationService> _logger;

//    public NotificationService(HouseofTutorContext db, ILogger<NotificationService> logger)
//    {
//        _db = db;
//        _logger = logger;
//    }

//    // Event writes happen after the business operation commits. A notification outage must not turn an already-successful API operation into a client-visible failure.
//    public Task TryNotifyNewTutorRequestAsync(int requestId, CancellationToken ct = default) => Safe(() => NotifyNewTutorRequestAsync(requestId, ct));
//    public Task TryNotifyRequestDecisionAsync(int requestId, bool accepted, CancellationToken ct = default) => Safe(() => NotifyRequestDecisionAsync(requestId, accepted, ct));
//    public Task TryNotifyClassRescheduledAsync(int requestId, CancellationToken ct = default) => Safe(() => NotifyClassRescheduledAsync(requestId, ct));
//    public Task TryNotifyPaymentRecordedAsync(int paymentId, CancellationToken ct = default) => Safe(() => NotifyPaymentRecordedAsync(paymentId, ct));
//    public Task TryNotifyPaymentConfirmedAsync(int paymentId, CancellationToken ct = default) => Safe(() => NotifyPaymentConfirmedAsync(paymentId, ct));
//    public Task TryNotifyPaymentRejectedAsync(int paymentId, string? rejectionReason, CancellationToken ct = default) => Safe(() => NotifyPaymentRejectedAsync(paymentId, rejectionReason, ct));

//    private async Task Safe(Func<Task> write)
//    {
//        try { await write(); }
//        catch (Exception ex) { _logger.LogError(ex, "Could not persist an in-app notification; business operation remains successful."); }
//    }

//    public async Task CreateAsync(int userId, string type, string title, string message,
//        string dedupeKey, int? requestId = null, int? paymentId = null, int? classId = null,
//        string? actionRoute = null, int? actionId = null, CancellationToken ct = default)
//    {
//        if (userId <= 0 || string.IsNullOrWhiteSpace(dedupeKey)) return;
//        if (await _db.Notifications.AnyAsync(n => n.UserId == userId && n.DedupeKey == dedupeKey, ct)) return;

//        _db.Notifications.Add(new Notification
//        {
//            UserId = userId,
//            NotificationType = type,
//            Title = title,
//            Message = message,
//            RelatedRequestId = requestId,
//            RelatedPaymentId = paymentId,
//            RelatedClassId = classId,
//            IsRead = false,
//            CreatedAt = DateTime.UtcNow,
//            DedupeKey = dedupeKey,
//            ActionRoute = actionRoute,
//            ActionId = actionId
//        });

//        try
//        {
//            await _db.SaveChangesAsync(ct);
//        }
//        catch (DbUpdateException ex) when (IsUniqueViolation(ex))
//        {
//            // Unique index is the final concurrency guard against duplicate event creation.
//            foreach (var entry in _db.ChangeTracker.Entries<Notification>().Where(e => e.State == EntityState.Added).ToList())
//                entry.State = EntityState.Detached;
//            _logger.LogDebug("Duplicate notification event suppressed: {DedupeKey}", dedupeKey);
//        }
//        catch
//        {
//            foreach (var entry in _db.ChangeTracker.Entries<Notification>().Where(e => e.State == EntityState.Added).ToList())
//                entry.State = EntityState.Detached;
//            throw;
//        }
//    }

//    public async Task NotifyNewTutorRequestAsync(int requestId, CancellationToken ct = default)
//    {
//        var data = await _db.Requests.AsNoTracking().Where(r => r.RequestId == requestId)
//            .Select(r => new { r.RequestId, r.TutorId, TutorUserId = r.Tutor!.UserId, Course = r.Course!.CourseTitle })
//            .FirstOrDefaultAsync(ct);
//        if (data?.TutorUserId is int userId)
//            await CreateAsync(userId, "NewTutorRequest", "New tutor request",
//                $"A student sent you a new request for {data.Course ?? "a class"}.",
//                $"request:new:{data.RequestId}:{userId}", requestId: data.RequestId,
//                actionRoute: "TutorStudentRequest", actionId: data.RequestId, ct: ct);
//    }

//    public async Task NotifyRequestDecisionAsync(int requestId, bool accepted, CancellationToken ct = default)
//    {
//        var data = await _db.Requests.AsNoTracking().Where(r => r.RequestId == requestId)
//            .Select(r => new { r.RequestId, r.StudentId, StudentUserId = r.Student!.UserId, Course = r.Course!.CourseTitle })
//            .FirstOrDefaultAsync(ct);
//        if (data?.StudentUserId is not int userId) return;
//        var type = accepted ? "RequestAccepted" : "RequestRejected";
//        var outcome = accepted ? "accepted" : "rejected";
//        await CreateAsync(userId, type, accepted ? "Request accepted" : "Request rejected",
//            $"Your request for {data.Course ?? "a class"} was {outcome} by the tutor.",
//            $"request:{outcome}:{data.RequestId}:{userId}", requestId: data.RequestId,
//            actionRoute: "StudentAllClasses", actionId: data.RequestId, ct: ct);
//    }

//    public async Task NotifyClassRescheduledAsync(int requestId, CancellationToken ct = default)
//    {
//        var data = await _db.Requests.AsNoTracking().Where(r => r.RequestId == requestId)
//            .Select(r => new {
//                r.RequestId,
//                r.StudentId,
//                r.TutorId,
//                StudentUserId = r.Student!.UserId,
//                TutorUserId = r.Tutor!.UserId,
//                r.ClassDate,
//                r.Time
//            })
//            .FirstOrDefaultAsync(ct);
//        if (data == null) return;
//        var time = data.ClassDate?.ToString("yyyy-MM-dd") + (string.IsNullOrWhiteSpace(data.Time) ? "" : $" at {data.Time}");
//        if (data.StudentUserId is int studentUser)
//            await CreateAsync(studentUser, "ClassRescheduled", "Class rescheduled",
//                $"Your class schedule changed to {time ?? "a new time"}.", $"class:rescheduled:{requestId}:{studentUser}",
//                requestId: requestId, classId: requestId, actionRoute: "StudentAllClasses", actionId: requestId, ct: ct);
//        if (data.TutorUserId is int tutorUser)
//            await CreateAsync(tutorUser, "ClassRescheduled", "Class rescheduled",
//                $"A class schedule changed to {time ?? "a new time"}.", $"class:rescheduled:{requestId}:{tutorUser}",
//                requestId: requestId, classId: requestId, actionRoute: "TutorAllClasses", actionId: requestId, ct: ct);
//    }

//    public async Task NotifyPaymentRecordedAsync(int paymentId, CancellationToken ct = default)
//    {
//        var p = await GetPaymentRecipientsAsync(paymentId, ct);
//        if (p == null) return;
//        if (p.TutorUserId is int tutorUser)
//            await CreateAsync(tutorUser, "PaymentRecorded", "Payment submitted",
//                $"A payment of {p.Amount:C} was recorded and is awaiting confirmation.", $"payment:recorded:{paymentId}:{tutorUser}",
//                paymentId: paymentId, actionRoute: "PaymentScreen", actionId: paymentId, ct: ct);
//        var payer = p.ParentUserId ?? p.StudentUserId;
//        if (payer is int payerUser)
//            await CreateAsync(payerUser, "PaymentRecorded", "Payment recorded",
//                $"Your payment of {p.Amount:C} was submitted successfully.", $"payment:recorded:{paymentId}:{payerUser}",
//                paymentId: paymentId, actionRoute: p.ParentUserId == payerUser ? "ParentChildFee" : "StudentFee",
//                actionId: p.ParentUserId == payerUser ? p.StudentId : paymentId, ct: ct);
//    }

//    public async Task NotifyPaymentConfirmedAsync(int paymentId, CancellationToken ct = default)
//    {
//        var p = await GetPaymentRecipientsAsync(paymentId, ct);
//        if (p == null) return;
//        var recipients = new[] { p.StudentUserId, p.ParentUserId, p.TutorUserId }.Where(x => x.HasValue).Select(x => x!.Value).Distinct();
//        foreach (var userId in recipients)
//        {
//            var route = userId == p.TutorUserId ? "PaymentScreen" : userId == p.ParentUserId ? "ParentChildFee" : "StudentFee";
//            var actionId = route == "ParentChildFee" ? p.StudentId : paymentId;
//            await CreateAsync(userId, "PaymentConfirmed", "Payment confirmed",
//                $"A payment of {p.Amount:C} has been confirmed by the tutor.", $"payment:confirmed:{paymentId}:{userId}",
//                paymentId: paymentId, actionRoute: route, actionId: actionId, ct: ct);
//        }
//    }

//    public async Task NotifyPaymentRejectedAsync(int paymentId, string? rejectionReason, CancellationToken ct = default)
//    {
//        var p = await GetPaymentRecipientsAsync(paymentId, ct);
//        if (p == null) return;
//        var reason = string.IsNullOrWhiteSpace(rejectionReason) ? "Please contact your tutor." : rejectionReason.Trim();
//        var recipients = new[] { p.StudentUserId, p.ParentUserId }.Where(x => x.HasValue).Select(x => x!.Value).Distinct();
//        foreach (var userId in recipients)
//        {
//            var isParent = userId == p.ParentUserId;
//            await CreateAsync(userId, "PaymentRejected", "Payment rejected",
//                $"A payment of {p.Amount:C} was rejected by the tutor. Reason: {reason} You can submit corrected payment proof.",
//                $"payment:rejected:{paymentId}:{userId}",
//                paymentId: paymentId,
//                actionRoute: isParent ? "ParentChildFee" : "StudentFee",
//                actionId: isParent ? p.StudentId : paymentId, ct: ct);
//        }
//    }

//    private async Task<PaymentRecipients?> GetPaymentRecipientsAsync(int paymentId, CancellationToken ct)
//    {
//        var p = await (from payment in _db.Payments.AsNoTracking()
//                       join fee in _db.StudentCourseFees.AsNoTracking() on payment.FeeId equals fee.FeeId
//                       join student in _db.Students.AsNoTracking() on fee.StudentId equals student.StudentId
//                       join tutor in _db.Tutors.AsNoTracking() on fee.TutorId equals tutor.TutorId
//                       where payment.PaymentId == paymentId
//                       select new
//                       {
//                           payment.Amount,
//                           StudentId = (int?)student.StudentId,
//                           StudentUserId = student.UserId,
//                           TutorUserId = tutor.UserId,
//                           student.FatherCnic,
//                           fee.FeeResponsibility
//                       }).FirstOrDefaultAsync(ct);
//        if (p == null) return null;
//        int? parentId = null;
//        var parentResponsible =
//            string.Equals(p.FeeResponsibility, "Parent", StringComparison.OrdinalIgnoreCase) ||
//            string.Equals(p.FeeResponsibility, "ByParent", StringComparison.OrdinalIgnoreCase);
//        if (parentResponsible)
//        {
//            if (!string.IsNullOrWhiteSpace(p.FatherCnic))
//                parentId = await _db.Users.AsNoTracking().Where(u => u.Role == "Parent" && u.Cnic == p.FatherCnic)
//                    .Select(u => (int?)u.UserId).FirstOrDefaultAsync(ct);

//            // Fallback: explicit Parent_Student link (used when CNIC is unavailable).
//            if (parentId == null && p.StudentId.HasValue)
//                parentId = await _db.ParentStudents.AsNoTracking()
//                    .Where(ps => ps.StudentId == p.StudentId && ps.Status == "Active")
//                    .Select(ps => (int?)ps.ParentUserId).FirstOrDefaultAsync(ct);
//        }
//        return new PaymentRecipients(p.Amount ?? 0, p.StudentId, p.StudentUserId, p.TutorUserId, parentId);
//    }

//    private static bool IsUniqueViolation(Exception ex)
//    {
//        while (ex != null)
//        {
//            if (ex is Microsoft.Data.SqlClient.SqlException sql && (sql.Number == 2601 || sql.Number == 2627)) return true;
//            ex = ex.InnerException!;
//        }
//        return false;
//    }

//    private sealed record PaymentRecipients(decimal Amount, int? StudentId, int? StudentUserId, int? TutorUserId, int? ParentUserId);
//}