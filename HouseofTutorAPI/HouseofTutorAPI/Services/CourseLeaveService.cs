using System.Data;
using System.Globalization;
using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

public sealed class CourseLeaveService
{
    private readonly HouseofTutorContext _db;
    private readonly ILogger<CourseLeaveService> _logger;

    public CourseLeaveService(
        HouseofTutorContext db,
        ILogger<CourseLeaveService> logger)
    {
        _db = db;
        _logger = logger;
    }

    public async Task<CourseLeaveOutcome> LeaveAsync(
        int requestGroupId,
        int actorUserId,
        string actorRole,
        CancellationToken cancellationToken)
    {
        if (requestGroupId <= 0)
            throw new CourseLeaveException(400, "A valid request_group_id is required.");

        if (!string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase) &&
            !string.Equals(actorRole, "Tutor", StringComparison.OrdinalIgnoreCase))
        {
            throw new CourseLeaveException(403, "Only the assigned Student or Tutor can leave this course.");
        }

        try
        {
            // Serializable isolation plus the unique RequestGroupId index on
            // Course_Leave_Settlement prevents two simultaneous leave calls
            // from charging/updating the same course twice.
            await using var transaction = await _db.Database.BeginTransactionAsync(
                IsolationLevel.Serializable,
                cancellationToken);

            var group = await _db.RequestGroups
                .SingleOrDefaultAsync(
                    g => g.RequestGroupId == requestGroupId,
                    cancellationToken);

            if (group is null)
                throw new CourseLeaveException(404, "Course request group was not found.");

            var student = await _db.Students
                .SingleOrDefaultAsync(
                    s => s.StudentId == group.StudentId,
                    cancellationToken);

            if (student is null)
                throw new CourseLeaveException(404, "The student for this course was not found.");

            int? actorTutorId = null;
            if (string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase))
            {
                if (student.UserId != actorUserId)
                    throw new CourseLeaveException(403, "You can only leave your own course.");
            }
            else
            {
                actorTutorId = await _db.Tutors
                    .Where(t => t.UserId == actorUserId)
                    .Select(t => (int?)t.TutorId)
                    .SingleOrDefaultAsync(cancellationToken);

                if (actorTutorId is null)
                    throw new CourseLeaveException(403, "The signed-in user is not a Tutor.");
            }

            var existingSettlement = await _db.CourseLeaveSettlements
                .AsNoTracking()
                .SingleOrDefaultAsync(
                    s => s.RequestGroupId == requestGroupId,
                    cancellationToken);

            if (existingSettlement is not null)
            {
                if (actorTutorId.HasValue && actorTutorId.Value != existingSettlement.TutorId)
                    throw new CourseLeaveException(403, "Only the assigned Tutor can view or repeat this leave action.");

                await transaction.CommitAsync(cancellationToken);
                return ToAlreadyLeftOutcome(existingSettlement);
            }

            if (string.Equals(group.Status, "Left", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(group.Status, "Cancelled", StringComparison.OrdinalIgnoreCase))
            {
                throw new CourseLeaveException(409, "This course has already been closed. No additional fee was calculated.");
            }

            var plan = await _db.RequestCoursePlans
                .SingleOrDefaultAsync(
                    p => p.RequestGroupId == requestGroupId,
                    cancellationToken);

            if (plan is not null &&
                string.Equals(plan.Status, "Completed", StringComparison.OrdinalIgnoreCase))
            {
                throw new CourseLeaveException(409, "A completed course cannot be left again.");
            }

            var groupRequests = await _db.Requests
                .Where(r => r.RequestGroupId == requestGroupId)
                .ToListAsync(cancellationToken);

            var acceptedTutorIds = groupRequests
                .Where(r => IsStatus(r.Status, "Accepted") || IsStatus(r.Status, "Complete"))
                .Where(r => r.TutorId.HasValue)
                .Select(r => r.TutorId!.Value)
                .Distinct()
                .ToArray();

            int? assignedTutorId = plan?.ApprovedByTutorId;
            if (!assignedTutorId.HasValue && acceptedTutorIds.Length == 1)
                assignedTutorId = acceptedTutorIds[0];

            if (!assignedTutorId.HasValue)
                throw new CourseLeaveException(409, "No single assigned Tutor was found for this course.");

            if (actorTutorId.HasValue && actorTutorId.Value != assignedTutorId.Value)
                throw new CourseLeaveException(403, "You are not the Tutor assigned to this course.");

            if (!groupRequests.Any(r => r.TutorId == assignedTutorId.Value))
                throw new CourseLeaveException(409, "The assigned Tutor is not linked to this course request.");

            var acceptedOrCompleteExists = groupRequests.Any(r =>
                IsStatus(r.Status, "Accepted") || IsStatus(r.Status, "Complete"));
            if (!acceptedOrCompleteExists)
                throw new CourseLeaveException(409, "Only an accepted course can be left.");

            var assignedRequests = groupRequests
                .Where(r => r.StudentId == group.StudentId &&
                            r.CourseId == group.CourseId &&
                            r.TutorId == assignedTutorId.Value)
                .ToList();

            // A rescheduled request supersedes its parent. Do not count a
            // superseded row even if historical data left it marked Complete.
            var supersededRequestIds = assignedRequests
                .Where(r => r.ParentRequestId.HasValue)
                .Select(r => r.ParentRequestId!.Value)
                .ToHashSet();

            // Classes paid through a study group fee are not charged again here.
            var groupBilled = await _db.GroupBilledRequests(new[] { assignedTutorId.Value }, cancellationToken);

            var completedRequests = assignedRequests
                .Where(r => IsStatus(r.Status, "Complete") &&
                            !supersededRequestIds.Contains(r.RequestId))
                .ToList();

            decimal totalHours = 0m;
            foreach (var completedRequest in completedRequests.Where(r => !groupBilled.Contains(r.RequestId)))
            {
                if (!TryGetClassHours(completedRequest.Time, out var classHours))
                {
                    throw new CourseLeaveException(
                        409,
                        $"Completed class {completedRequest.RequestId} has an unreadable time range. No leave changes were saved.");
                }

                totalHours += classHours;
            }

            decimal hourlyRate = 0m;
            if (completedRequests.Count > 0)
            {
                var rate = await _db.TutorCourseRates
                    .FirstOrDefaultAsync(
                        r => r.TutorId == assignedTutorId.Value && r.CourseId == group.CourseId,
                        cancellationToken);

                if (rate is null)
                    throw new CourseLeaveException(409, "The Tutor's hourly rate is missing. No leave changes were saved.");

                hourlyRate = rate.HourlyRate;

                // EXTENDED TEACHING RADIUS: the settlement uses the same
                // server-side fee rule as the search screen and the
                // mark-course-done fee. When the Visiting tutor enabled
                // "I Also Teach Outside My Radius" and this student's
                // stored location is outside the normal radius but within
                // the extended radius, the agreed DOUBLE hourly rate is
                // charged. Inside the normal radius: normal rate.
                var assignedTutor = await _db.Tutors
                    .AsNoTracking()
                    .FirstOrDefaultAsync(
                        t => t.TutorId == assignedTutorId.Value,
                        cancellationToken);

                // The multiplier agreed at booking decides; older bookings use the locations.
                if (BookingFees.Agreed(completedRequests) is decimal agreed)
                {
                    hourlyRate *= agreed;
                }
                else if (assignedTutor != null && assignedTutor.TeachOutsideRadius)
                {
                    var radiusMatch = ExtendedRadiusPolicy.EvaluateMatch(
                        assignedTutor,
                        student.Latitude,
                        student.Longitude);

                    hourlyRate = ExtendedRadiusPolicy.ApplyFeeMultiplier(
                        hourlyRate,
                        radiusMatch);
                }
            }

            // Store money to cents. The basis is only completed request rows;
            // requested/planned classes and future sessions are never billed.
            totalHours = decimal.Round(totalHours, 2, MidpointRounding.AwayFromZero);
            var payableAmount = decimal.Round(
                totalHours * hourlyRate,
                2,
                MidpointRounding.AwayFromZero);
            // One-to-one make-up classes of this booking are part of the course fee.
            payableAmount += await _db.OneToOneMakeupFee(assignedTutorId.Value, group.StudentId, group.CourseId,
                new int?[] { requestGroupId }, cancellationToken);

            var fee = await _db.StudentCourseFees
                .SingleOrDefaultAsync(
                    f => f.StudentId == group.StudentId &&
                         f.TutorId == assignedTutorId.Value &&
                         f.CourseId == group.CourseId,
                    cancellationToken);

            if (fee is null)
            {
                fee = new StudentCourseFee
                {
                    StudentId = group.StudentId,
                    TutorId = assignedTutorId.Value,
                    CourseId = group.CourseId,
                    TotalFee = payableAmount,
                    FeeResponsibility = string.IsNullOrWhiteSpace(student.FeeResponsibility)
                        ? "Parent"
                        : student.FeeResponsibility,
                    CreatedDate = DateTime.UtcNow
                };
                _db.StudentCourseFees.Add(fee);
            }
            else
            {
                // The existing fee row is unique per Student/Tutor/Course.
                // Update it to the final amount due; do not create Payment rows.
                fee.TotalFee = payableAmount;
                fee.CreatedDate = DateTime.UtcNow;
            }

            await _db.SaveChangesAsync(cancellationToken);

            var settlement = new CourseLeaveSettlement
            {
                RequestGroupId = group.RequestGroupId,
                FeeId = fee.FeeId,
                StudentId = group.StudentId,
                TutorId = assignedTutorId.Value,
                CourseId = group.CourseId,
                InitiatedByUserId = actorUserId,
                InitiatedByRole = string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase)
                    ? "Student"
                    : "Tutor",
                CompletedClassCount = completedRequests.Count,
                CompletedHours = totalHours,
                HourlyRate = hourlyRate,
                PayableAmount = payableAmount,
                CreatedDate = DateTime.UtcNow
            };
            _db.CourseLeaveSettlements.Add(settlement);

            // Completed class rows remain intact for history. All still-open
            // requests in this series (including queued alternative Tutors)
            // are cancelled, so the background queue and both calendars release.
            var activeStatuses = new[] { "Pending", "Queued", "Accepted", "Searching" };
            var cancelledClassCount = 0;
            foreach (var request in groupRequests)
            {
                if (activeStatuses.Any(status => IsStatus(request.Status, status)))
                {
                    request.Status = "Left";
                    cancelledClassCount++;
                }
            }

            group.Status = "Left";
            group.CurrentRequestId = null;

            if (plan is not null)
            {
                plan.Status = "Left";
                plan.TargetEndDate = DateOnly.FromDateTime(DateTime.UtcNow);

                var planSessions = await _db.CoursePlanSessions
                    .Where(s => s.PlanId == plan.PlanId)
                    .ToListAsync(cancellationToken);

                foreach (var session in planSessions.Where(s => IsStatus(s.Status, "Scheduled")))
                {
                    var matchesCompletedRequest = completedRequests.Any(r =>
                        r.ClassDate.HasValue &&
                        r.ClassDate.Value == session.ClassDate &&
                        TryGetClassTimeRange(r.Time, out var start, out var end) &&
                        start == session.StartTime &&
                        end == session.EndTime);

                    session.Status = matchesCompletedRequest ? "Completed" : "Cancelled";
                }
            }

            // These are request-specific weekly selections, not the user's
            // master availability rows in Schedule/Student_Schedule. Removing
            // only this group's selections releases the booked weekly slots
            // while preserving each person's general availability.
            var requestIds = groupRequests.Select(r => r.RequestId).ToArray();
            if (requestIds.Length > 0)
            {
                var requestSlots = await _db.RequestSlots
                    .Where(s => requestIds.Contains(s.RequestId))
                    .ToListAsync(cancellationToken);
                _db.RequestSlots.RemoveRange(requestSlots);
            }

            await _db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);

            return new CourseLeaveOutcome(
                Success: true,
                AlreadyProcessed: false,
                Message: "Course left successfully. The payable fee includes completed classes only.",
                RequestGroupId: group.RequestGroupId,
                StudentId: group.StudentId,
                TutorId: assignedTutorId.Value,
                CourseId: group.CourseId,
                CompletedClasses: completedRequests.Count,
                CompletedHours: totalHours,
                HourlyRate: hourlyRate,
                PayableAmount: payableAmount,
                CancelledFutureClasses: cancelledClassCount);
        }
        catch (DbUpdateException ex)
        {
            // A concurrent request may have won the unique settlement race.
            // Treat that as an idempotent success if its record now exists.
            var settled = await _db.CourseLeaveSettlements
                .AsNoTracking()
                .SingleOrDefaultAsync(
                    s => s.RequestGroupId == requestGroupId,
                    cancellationToken);

            if (settled is not null)
                return ToAlreadyLeftOutcome(settled);

            _logger.LogError(ex, "Could not save leave-course settlement for RequestGroup {RequestGroupId}.", requestGroupId);
            throw;
        }
    }

    private static CourseLeaveOutcome ToAlreadyLeftOutcome(CourseLeaveSettlement settlement) =>
        new(
            Success: true,
            AlreadyProcessed: true,
            Message: "This course was already left. No additional fee was calculated.",
            RequestGroupId: settlement.RequestGroupId,
            StudentId: settlement.StudentId,
            TutorId: settlement.TutorId,
            CourseId: settlement.CourseId,
            CompletedClasses: settlement.CompletedClassCount,
            CompletedHours: settlement.CompletedHours,
            HourlyRate: settlement.HourlyRate,
            PayableAmount: settlement.PayableAmount,
            CancelledFutureClasses: 0);

    private static bool IsStatus(string? value, string expected) =>
        string.Equals(value, expected, StringComparison.OrdinalIgnoreCase);

    private static bool TryGetClassHours(string? timeRange, out decimal hours)
    {
        hours = 0m;
        if (!TryGetClassTimeRange(timeRange, out var start, out var end))
            return false;

        var duration = (end - start).TotalMinutes;
        if (duration <= 0)
            duration += 24 * 60;

        if (duration <= 0 || duration > 24 * 60)
            return false;

        hours = (decimal)duration / 60m;
        return true;
    }

    private static bool TryGetClassTimeRange(
        string? timeRange,
        out TimeOnly start,
        out TimeOnly end)
    {
        start = default;
        end = default;
        if (string.IsNullOrWhiteSpace(timeRange))
            return false;

        var separatorIndex = timeRange.IndexOf('-');
        if (separatorIndex <= 0 || separatorIndex >= timeRange.Length - 1)
            return false;

        var startText = timeRange[..separatorIndex].Trim();
        var endText = timeRange[(separatorIndex + 1)..].Trim();

        if (!HasAmPm(startText) && TryGetAmPm(endText, out var suffix))
            startText = $"{startText} {suffix}";

        if (!TimeOnly.TryParse(startText, CultureInfo.InvariantCulture, DateTimeStyles.None, out start) ||
            !TimeOnly.TryParse(endText, CultureInfo.InvariantCulture, DateTimeStyles.None, out end))
        {
            return false;
        }

        // Resolve common shorthand such as "11:00-1:00 PM" as 11 AM–1 PM.
        if (end <= start && !HasAmPm(timeRange[..separatorIndex]) &&
            TryGetAmPm(endText, out var endSuffix) && endSuffix == "PM" &&
            TimeOnly.TryParse($"{timeRange[..separatorIndex].Trim()} AM", CultureInfo.InvariantCulture, DateTimeStyles.None, out var morningStart) &&
            TimeOnly.TryParse(endText, CultureInfo.InvariantCulture, DateTimeStyles.None, out var afternoonEnd) &&
            afternoonEnd > morningStart)
        {
            start = morningStart;
            end = afternoonEnd;
        }

        return true;
    }

    private static bool HasAmPm(string value) =>
        value.Contains("AM", StringComparison.OrdinalIgnoreCase) ||
        value.Contains("PM", StringComparison.OrdinalIgnoreCase);

    private static bool TryGetAmPm(string value, out string suffix)
    {
        if (value.Contains("PM", StringComparison.OrdinalIgnoreCase))
        {
            suffix = "PM";
            return true;
        }

        if (value.Contains("AM", StringComparison.OrdinalIgnoreCase))
        {
            suffix = "AM";
            return true;
        }

        suffix = string.Empty;
        return false;
    }
}

public sealed record CourseLeaveOutcome(
    bool Success,
    bool AlreadyProcessed,
    string Message,
    int RequestGroupId,
    int StudentId,
    int TutorId,
    int CourseId,
    int CompletedClasses,
    decimal CompletedHours,
    decimal HourlyRate,
    decimal PayableAmount,
    int CancelledFutureClasses);

public sealed class CourseLeaveException : Exception
{
    public CourseLeaveException(int statusCode, string message) : base(message)
    {
        StatusCode = statusCode;
    }

    public int StatusCode { get; }
}








































//using System.Data;
//using System.Globalization;
//using HouseofTutorAPI.Models;
//using Microsoft.EntityFrameworkCore;

//namespace HouseofTutorAPI.Services;

//public sealed class CourseLeaveService
//{
//    private readonly HouseofTutorContext _db;
//    private readonly ILogger<CourseLeaveService> _logger;

//    public CourseLeaveService(
//        HouseofTutorContext db,
//        ILogger<CourseLeaveService> logger)
//    {
//        _db = db;
//        _logger = logger;
//    }

//    public async Task<CourseLeaveOutcome> LeaveAsync(
//        int requestGroupId,
//        int actorUserId,
//        string actorRole,
//        CancellationToken cancellationToken)
//    {
//        if (requestGroupId <= 0)
//            throw new CourseLeaveException(400, "A valid request_group_id is required.");

//        if (!string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase) &&
//            !string.Equals(actorRole, "Tutor", StringComparison.OrdinalIgnoreCase))
//        {
//            throw new CourseLeaveException(403, "Only the assigned Student or Tutor can leave this course.");
//        }

//        try
//        {
//            // Serializable isolation plus the unique RequestGroupId index on
//            // Course_Leave_Settlement prevents two simultaneous leave calls
//            // from charging/updating the same course twice.
//            await using var transaction = await _db.Database.BeginTransactionAsync(
//                IsolationLevel.Serializable,
//                cancellationToken);

//            var group = await _db.RequestGroups
//                .SingleOrDefaultAsync(
//                    g => g.RequestGroupId == requestGroupId,
//                    cancellationToken);

//            if (group is null)
//                throw new CourseLeaveException(404, "Course request group was not found.");

//            var student = await _db.Students
//                .SingleOrDefaultAsync(
//                    s => s.StudentId == group.StudentId,
//                    cancellationToken);

//            if (student is null)
//                throw new CourseLeaveException(404, "The student for this course was not found.");

//            int? actorTutorId = null;
//            if (string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase))
//            {
//                if (student.UserId != actorUserId)
//                    throw new CourseLeaveException(403, "You can only leave your own course.");
//            }
//            else
//            {
//                actorTutorId = await _db.Tutors
//                    .Where(t => t.UserId == actorUserId)
//                    .Select(t => (int?)t.TutorId)
//                    .SingleOrDefaultAsync(cancellationToken);

//                if (actorTutorId is null)
//                    throw new CourseLeaveException(403, "The signed-in user is not a Tutor.");
//            }

//            var existingSettlement = await _db.CourseLeaveSettlements
//                .AsNoTracking()
//                .SingleOrDefaultAsync(
//                    s => s.RequestGroupId == requestGroupId,
//                    cancellationToken);

//            if (existingSettlement is not null)
//            {
//                if (actorTutorId.HasValue && actorTutorId.Value != existingSettlement.TutorId)
//                    throw new CourseLeaveException(403, "Only the assigned Tutor can view or repeat this leave action.");

//                await transaction.CommitAsync(cancellationToken);
//                return ToAlreadyLeftOutcome(existingSettlement);
//            }

//            if (string.Equals(group.Status, "Left", StringComparison.OrdinalIgnoreCase) ||
//                string.Equals(group.Status, "Cancelled", StringComparison.OrdinalIgnoreCase))
//            {
//                throw new CourseLeaveException(409, "This course has already been closed. No additional fee was calculated.");
//            }

//            var plan = await _db.RequestCoursePlans
//                .SingleOrDefaultAsync(
//                    p => p.RequestGroupId == requestGroupId,
//                    cancellationToken);

//            if (plan is not null &&
//                string.Equals(plan.Status, "Completed", StringComparison.OrdinalIgnoreCase))
//            {
//                throw new CourseLeaveException(409, "A completed course cannot be left again.");
//            }

//            var groupRequests = await _db.Requests
//                .Where(r => r.RequestGroupId == requestGroupId)
//                .ToListAsync(cancellationToken);

//            var acceptedTutorIds = groupRequests
//                .Where(r => IsStatus(r.Status, "Accepted") || IsStatus(r.Status, "Complete"))
//                .Where(r => r.TutorId.HasValue)
//                .Select(r => r.TutorId!.Value)
//                .Distinct()
//                .ToArray();

//            int? assignedTutorId = plan?.ApprovedByTutorId;
//            if (!assignedTutorId.HasValue && acceptedTutorIds.Length == 1)
//                assignedTutorId = acceptedTutorIds[0];

//            if (!assignedTutorId.HasValue)
//                throw new CourseLeaveException(409, "No single assigned Tutor was found for this course.");

//            if (actorTutorId.HasValue && actorTutorId.Value != assignedTutorId.Value)
//                throw new CourseLeaveException(403, "You are not the Tutor assigned to this course.");

//            if (!groupRequests.Any(r => r.TutorId == assignedTutorId.Value))
//                throw new CourseLeaveException(409, "The assigned Tutor is not linked to this course request.");

//            var acceptedOrCompleteExists = groupRequests.Any(r =>
//                IsStatus(r.Status, "Accepted") || IsStatus(r.Status, "Complete"));
//            if (!acceptedOrCompleteExists)
//                throw new CourseLeaveException(409, "Only an accepted course can be left.");

//            var assignedRequests = groupRequests
//                .Where(r => r.StudentId == group.StudentId &&
//                            r.CourseId == group.CourseId &&
//                            r.TutorId == assignedTutorId.Value)
//                .ToList();

//            // A rescheduled request supersedes its parent. Do not count a
//            // superseded row even if historical data left it marked Complete.
//            var supersededRequestIds = assignedRequests
//                .Where(r => r.ParentRequestId.HasValue)
//                .Select(r => r.ParentRequestId!.Value)
//                .ToHashSet();

//            var completedRequests = assignedRequests
//                .Where(r => IsStatus(r.Status, "Complete") &&
//                            !supersededRequestIds.Contains(r.RequestId))
//                .ToList();

//            decimal totalHours = 0m;
//            foreach (var completedRequest in completedRequests)
//            {
//                if (!TryGetClassHours(completedRequest.Time, out var classHours))
//                {
//                    throw new CourseLeaveException(
//                        409,
//                        $"Completed class {completedRequest.RequestId} has an unreadable time range. No leave changes were saved.");
//                }

//                totalHours += classHours;
//            }

//            decimal hourlyRate = 0m;
//            if (completedRequests.Count > 0)
//            {
//                var rate = await _db.TutorCourseRates
//                    .FirstOrDefaultAsync(
//                        r => r.TutorId == assignedTutorId.Value && r.CourseId == group.CourseId,
//                        cancellationToken);

//                if (rate is null)
//                    throw new CourseLeaveException(409, "The Tutor's hourly rate is missing. No leave changes were saved.");

//                hourlyRate = rate.HourlyRate;

//                // EXTENDED TEACHING RADIUS: the settlement uses the same
//                // server-side fee rule as the search screen and the
//                // mark-course-done fee. When the Visiting tutor enabled
//                // "I Also Teach Outside My Radius" and this student's
//                // stored location is outside the normal radius but within
//                // the extended radius, the agreed DOUBLE hourly rate is
//                // charged. Inside the normal radius: normal rate.
//                var assignedTutor = await _db.Tutors
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(
//                        t => t.TutorId == assignedTutorId.Value,
//                        cancellationToken);

//                if (assignedTutor != null && assignedTutor.TeachOutsideRadius)
//                {
//                    var radiusMatch = ExtendedRadiusPolicy.EvaluateMatch(
//                        assignedTutor,
//                        student.Latitude,
//                        student.Longitude);

//                    hourlyRate = ExtendedRadiusPolicy.ApplyFeeMultiplier(
//                        hourlyRate,
//                        radiusMatch);
//                }
//            }

//            // Store money to cents. The basis is only completed request rows;
//            // requested/planned classes and future sessions are never billed.
//            totalHours = decimal.Round(totalHours, 2, MidpointRounding.AwayFromZero);
//            var payableAmount = decimal.Round(
//                totalHours * hourlyRate,
//                2,
//                MidpointRounding.AwayFromZero);

//            var fee = await _db.StudentCourseFees
//                .SingleOrDefaultAsync(
//                    f => f.StudentId == group.StudentId &&
//                         f.TutorId == assignedTutorId.Value &&
//                         f.CourseId == group.CourseId,
//                    cancellationToken);

//            if (fee is null)
//            {
//                fee = new StudentCourseFee
//                {
//                    StudentId = group.StudentId,
//                    TutorId = assignedTutorId.Value,
//                    CourseId = group.CourseId,
//                    TotalFee = payableAmount,
//                    FeeResponsibility = string.IsNullOrWhiteSpace(student.FeeResponsibility)
//                        ? "Parent"
//                        : student.FeeResponsibility,
//                    CreatedDate = DateTime.UtcNow
//                };
//                _db.StudentCourseFees.Add(fee);
//            }
//            else
//            {
//                // The existing fee row is unique per Student/Tutor/Course.
//                // Update it to the final amount due; do not create Payment rows.
//                fee.TotalFee = payableAmount;
//                fee.CreatedDate = DateTime.UtcNow;
//            }

//            await _db.SaveChangesAsync(cancellationToken);

//            var settlement = new CourseLeaveSettlement
//            {
//                RequestGroupId = group.RequestGroupId,
//                FeeId = fee.FeeId,
//                StudentId = group.StudentId,
//                TutorId = assignedTutorId.Value,
//                CourseId = group.CourseId,
//                InitiatedByUserId = actorUserId,
//                InitiatedByRole = string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase)
//                    ? "Student"
//                    : "Tutor",
//                CompletedClassCount = completedRequests.Count,
//                CompletedHours = totalHours,
//                HourlyRate = hourlyRate,
//                PayableAmount = payableAmount,
//                CreatedDate = DateTime.UtcNow
//            };
//            _db.CourseLeaveSettlements.Add(settlement);

//            // Completed class rows remain intact for history. All still-open
//            // requests in this series (including queued alternative Tutors)
//            // are cancelled, so the background queue and both calendars release.
//            var activeStatuses = new[] { "Pending", "Queued", "Accepted", "Searching" };
//            var cancelledClassCount = 0;
//            foreach (var request in groupRequests)
//            {
//                if (activeStatuses.Any(status => IsStatus(request.Status, status)))
//                {
//                    request.Status = "Left";
//                    cancelledClassCount++;
//                }
//            }

//            group.Status = "Left";
//            group.CurrentRequestId = null;

//            if (plan is not null)
//            {
//                plan.Status = "Left";
//                plan.TargetEndDate = DateOnly.FromDateTime(DateTime.UtcNow);

//                var planSessions = await _db.CoursePlanSessions
//                    .Where(s => s.PlanId == plan.PlanId)
//                    .ToListAsync(cancellationToken);

//                foreach (var session in planSessions.Where(s => IsStatus(s.Status, "Scheduled")))
//                {
//                    var matchesCompletedRequest = completedRequests.Any(r =>
//                        r.ClassDate.HasValue &&
//                        r.ClassDate.Value == session.ClassDate &&
//                        TryGetClassTimeRange(r.Time, out var start, out var end) &&
//                        start == session.StartTime &&
//                        end == session.EndTime);

//                    session.Status = matchesCompletedRequest ? "Completed" : "Cancelled";
//                }
//            }

//            // These are request-specific weekly selections, not the user's
//            // master availability rows in Schedule/Student_Schedule. Removing
//            // only this group's selections releases the booked weekly slots
//            // while preserving each person's general availability.
//            var requestIds = groupRequests.Select(r => r.RequestId).ToArray();
//            if (requestIds.Length > 0)
//            {
//                var requestSlots = await _db.RequestSlots
//                    .Where(s => requestIds.Contains(s.RequestId))
//                    .ToListAsync(cancellationToken);
//                _db.RequestSlots.RemoveRange(requestSlots);
//            }

//            await _db.SaveChangesAsync(cancellationToken);
//            await transaction.CommitAsync(cancellationToken);

//            return new CourseLeaveOutcome(
//                Success: true,
//                AlreadyProcessed: false,
//                Message: "Course left successfully. The payable fee includes completed classes only.",
//                RequestGroupId: group.RequestGroupId,
//                StudentId: group.StudentId,
//                TutorId: assignedTutorId.Value,
//                CourseId: group.CourseId,
//                CompletedClasses: completedRequests.Count,
//                CompletedHours: totalHours,
//                HourlyRate: hourlyRate,
//                PayableAmount: payableAmount,
//                CancelledFutureClasses: cancelledClassCount);
//        }
//        catch (DbUpdateException ex)
//        {
//            // A concurrent request may have won the unique settlement race.
//            // Treat that as an idempotent success if its record now exists.
//            var settled = await _db.CourseLeaveSettlements
//                .AsNoTracking()
//                .SingleOrDefaultAsync(
//                    s => s.RequestGroupId == requestGroupId,
//                    cancellationToken);

//            if (settled is not null)
//                return ToAlreadyLeftOutcome(settled);

//            _logger.LogError(ex, "Could not save leave-course settlement for RequestGroup {RequestGroupId}.", requestGroupId);
//            throw;
//        }
//    }

//    private static CourseLeaveOutcome ToAlreadyLeftOutcome(CourseLeaveSettlement settlement) =>
//        new(
//            Success: true,
//            AlreadyProcessed: true,
//            Message: "This course was already left. No additional fee was calculated.",
//            RequestGroupId: settlement.RequestGroupId,
//            StudentId: settlement.StudentId,
//            TutorId: settlement.TutorId,
//            CourseId: settlement.CourseId,
//            CompletedClasses: settlement.CompletedClassCount,
//            CompletedHours: settlement.CompletedHours,
//            HourlyRate: settlement.HourlyRate,
//            PayableAmount: settlement.PayableAmount,
//            CancelledFutureClasses: 0);

//    private static bool IsStatus(string? value, string expected) =>
//        string.Equals(value, expected, StringComparison.OrdinalIgnoreCase);

//    private static bool TryGetClassHours(string? timeRange, out decimal hours)
//    {
//        hours = 0m;
//        if (!TryGetClassTimeRange(timeRange, out var start, out var end))
//            return false;

//        var duration = (end - start).TotalMinutes;
//        if (duration <= 0)
//            duration += 24 * 60;

//        if (duration <= 0 || duration > 24 * 60)
//            return false;

//        hours = (decimal)duration / 60m;
//        return true;
//    }

//    private static bool TryGetClassTimeRange(
//        string? timeRange,
//        out TimeOnly start,
//        out TimeOnly end)
//    {
//        start = default;
//        end = default;
//        if (string.IsNullOrWhiteSpace(timeRange))
//            return false;

//        var separatorIndex = timeRange.IndexOf('-');
//        if (separatorIndex <= 0 || separatorIndex >= timeRange.Length - 1)
//            return false;

//        var startText = timeRange[..separatorIndex].Trim();
//        var endText = timeRange[(separatorIndex + 1)..].Trim();

//        if (!HasAmPm(startText) && TryGetAmPm(endText, out var suffix))
//            startText = $"{startText} {suffix}";

//        if (!TimeOnly.TryParse(startText, CultureInfo.InvariantCulture, DateTimeStyles.None, out start) ||
//            !TimeOnly.TryParse(endText, CultureInfo.InvariantCulture, DateTimeStyles.None, out end))
//        {
//            return false;
//        }

//        // Resolve common shorthand such as "11:00-1:00 PM" as 11 AM–1 PM.
//        if (end <= start && !HasAmPm(timeRange[..separatorIndex]) &&
//            TryGetAmPm(endText, out var endSuffix) && endSuffix == "PM" &&
//            TimeOnly.TryParse($"{timeRange[..separatorIndex].Trim()} AM", CultureInfo.InvariantCulture, DateTimeStyles.None, out var morningStart) &&
//            TimeOnly.TryParse(endText, CultureInfo.InvariantCulture, DateTimeStyles.None, out var afternoonEnd) &&
//            afternoonEnd > morningStart)
//        {
//            start = morningStart;
//            end = afternoonEnd;
//        }

//        return true;
//    }

//    private static bool HasAmPm(string value) =>
//        value.Contains("AM", StringComparison.OrdinalIgnoreCase) ||
//        value.Contains("PM", StringComparison.OrdinalIgnoreCase);

//    private static bool TryGetAmPm(string value, out string suffix)
//    {
//        if (value.Contains("PM", StringComparison.OrdinalIgnoreCase))
//        {
//            suffix = "PM";
//            return true;
//        }

//        if (value.Contains("AM", StringComparison.OrdinalIgnoreCase))
//        {
//            suffix = "AM";
//            return true;
//        }

//        suffix = string.Empty;
//        return false;
//    }
//}

//public sealed record CourseLeaveOutcome(
//    bool Success,
//    bool AlreadyProcessed,
//    string Message,
//    int RequestGroupId,
//    int StudentId,
//    int TutorId,
//    int CourseId,
//    int CompletedClasses,
//    decimal CompletedHours,
//    decimal HourlyRate,
//    decimal PayableAmount,
//    int CancelledFutureClasses);

//public sealed class CourseLeaveException : Exception
//{
//    public CourseLeaveException(int statusCode, string message) : base(message)
//    {
//        StatusCode = statusCode;
//    }

//    public int StatusCode { get; }
//}
































////using System.Data;
////using System.Globalization;
////using HouseofTutorAPI.Models;
////using Microsoft.EntityFrameworkCore;

////namespace HouseofTutorAPI.Services;

////public sealed class CourseLeaveService
////{
////    private readonly HouseofTutorContext _db;
////    private readonly ILogger<CourseLeaveService> _logger;

////    public CourseLeaveService(
////        HouseofTutorContext db,
////        ILogger<CourseLeaveService> logger)
////    {
////        _db = db;
////        _logger = logger;
////    }

////    public async Task<CourseLeaveOutcome> LeaveAsync(
////        int requestGroupId,
////        int actorUserId,
////        string actorRole,
////        CancellationToken cancellationToken)
////    {
////        if (requestGroupId <= 0)
////            throw new CourseLeaveException(400, "A valid request_group_id is required.");

////        if (!string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase) &&
////            !string.Equals(actorRole, "Tutor", StringComparison.OrdinalIgnoreCase))
////        {
////            throw new CourseLeaveException(403, "Only the assigned Student or Tutor can leave this course.");
////        }

////        try
////        {
////            // Serializable isolation plus the unique RequestGroupId index on
////            // Course_Leave_Settlement prevents two simultaneous leave calls
////            // from charging/updating the same course twice.
////            await using var transaction = await _db.Database.BeginTransactionAsync(
////                IsolationLevel.Serializable,
////                cancellationToken);

////            var group = await _db.RequestGroups
////                .SingleOrDefaultAsync(
////                    g => g.RequestGroupId == requestGroupId,
////                    cancellationToken);

////            if (group is null)
////                throw new CourseLeaveException(404, "Course request group was not found.");

////            var student = await _db.Students
////                .SingleOrDefaultAsync(
////                    s => s.StudentId == group.StudentId,
////                    cancellationToken);

////            if (student is null)
////                throw new CourseLeaveException(404, "The student for this course was not found.");

////            int? actorTutorId = null;
////            if (string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase))
////            {
////                if (student.UserId != actorUserId)
////                    throw new CourseLeaveException(403, "You can only leave your own course.");
////            }
////            else
////            {
////                actorTutorId = await _db.Tutors
////                    .Where(t => t.UserId == actorUserId)
////                    .Select(t => (int?)t.TutorId)
////                    .SingleOrDefaultAsync(cancellationToken);

////                if (actorTutorId is null)
////                    throw new CourseLeaveException(403, "The signed-in user is not a Tutor.");
////            }

////            var existingSettlement = await _db.CourseLeaveSettlements
////                .AsNoTracking()
////                .SingleOrDefaultAsync(
////                    s => s.RequestGroupId == requestGroupId,
////                    cancellationToken);

////            if (existingSettlement is not null)
////            {
////                if (actorTutorId.HasValue && actorTutorId.Value != existingSettlement.TutorId)
////                    throw new CourseLeaveException(403, "Only the assigned Tutor can view or repeat this leave action.");

////                await transaction.CommitAsync(cancellationToken);
////                return ToAlreadyLeftOutcome(existingSettlement);
////            }

////            if (string.Equals(group.Status, "Left", StringComparison.OrdinalIgnoreCase) ||
////                string.Equals(group.Status, "Cancelled", StringComparison.OrdinalIgnoreCase))
////            {
////                throw new CourseLeaveException(409, "This course has already been closed. No additional fee was calculated.");
////            }

////            var plan = await _db.RequestCoursePlans
////                .SingleOrDefaultAsync(
////                    p => p.RequestGroupId == requestGroupId,
////                    cancellationToken);

////            if (plan is not null &&
////                string.Equals(plan.Status, "Completed", StringComparison.OrdinalIgnoreCase))
////            {
////                throw new CourseLeaveException(409, "A completed course cannot be left again.");
////            }

////            var groupRequests = await _db.Requests
////                .Where(r => r.RequestGroupId == requestGroupId)
////                .ToListAsync(cancellationToken);

////            var acceptedTutorIds = groupRequests
////                .Where(r => IsStatus(r.Status, "Accepted") || IsStatus(r.Status, "Complete"))
////                .Where(r => r.TutorId.HasValue)
////                .Select(r => r.TutorId!.Value)
////                .Distinct()
////                .ToArray();

////            int? assignedTutorId = plan?.ApprovedByTutorId;
////            if (!assignedTutorId.HasValue && acceptedTutorIds.Length == 1)
////                assignedTutorId = acceptedTutorIds[0];

////            if (!assignedTutorId.HasValue)
////                throw new CourseLeaveException(409, "No single assigned Tutor was found for this course.");

////            if (actorTutorId.HasValue && actorTutorId.Value != assignedTutorId.Value)
////                throw new CourseLeaveException(403, "You are not the Tutor assigned to this course.");

////            if (!groupRequests.Any(r => r.TutorId == assignedTutorId.Value))
////                throw new CourseLeaveException(409, "The assigned Tutor is not linked to this course request.");

////            var acceptedOrCompleteExists = groupRequests.Any(r =>
////                IsStatus(r.Status, "Accepted") || IsStatus(r.Status, "Complete"));
////            if (!acceptedOrCompleteExists)
////                throw new CourseLeaveException(409, "Only an accepted course can be left.");

////            var assignedRequests = groupRequests
////                .Where(r => r.StudentId == group.StudentId &&
////                            r.CourseId == group.CourseId &&
////                            r.TutorId == assignedTutorId.Value)
////                .ToList();

////            // A rescheduled request supersedes its parent. Do not count a
////            // superseded row even if historical data left it marked Complete.
////            var supersededRequestIds = assignedRequests
////                .Where(r => r.ParentRequestId.HasValue)
////                .Select(r => r.ParentRequestId!.Value)
////                .ToHashSet();

////            var completedRequests = assignedRequests
////                .Where(r => IsStatus(r.Status, "Complete") &&
////                            !supersededRequestIds.Contains(r.RequestId))
////                .ToList();

////            decimal totalHours = 0m;
////            foreach (var completedRequest in completedRequests)
////            {
////                if (!TryGetClassHours(completedRequest.Time, out var classHours))
////                {
////                    throw new CourseLeaveException(
////                        409,
////                        $"Completed class {completedRequest.RequestId} has an unreadable time range. No leave changes were saved.");
////                }

////                totalHours += classHours;
////            }

////            decimal hourlyRate = 0m;
////            if (completedRequests.Count > 0)
////            {
////                var rate = await _db.TutorCourseRates
////                    .FirstOrDefaultAsync(
////                        r => r.TutorId == assignedTutorId.Value && r.CourseId == group.CourseId,
////                        cancellationToken);

////                if (rate is null)
////                    throw new CourseLeaveException(409, "The Tutor's hourly rate is missing. No leave changes were saved.");

////                hourlyRate = rate.HourlyRate;
////            }

////            // Store money to cents. The basis is only completed request rows;
////            // requested/planned classes and future sessions are never billed.
////            totalHours = decimal.Round(totalHours, 2, MidpointRounding.AwayFromZero);
////            var payableAmount = decimal.Round(
////                totalHours * hourlyRate,
////                2,
////                MidpointRounding.AwayFromZero);

////            var fee = await _db.StudentCourseFees
////                .SingleOrDefaultAsync(
////                    f => f.StudentId == group.StudentId &&
////                         f.TutorId == assignedTutorId.Value &&
////                         f.CourseId == group.CourseId,
////                    cancellationToken);

////            if (fee is null)
////            {
////                fee = new StudentCourseFee
////                {
////                    StudentId = group.StudentId,
////                    TutorId = assignedTutorId.Value,
////                    CourseId = group.CourseId,
////                    TotalFee = payableAmount,
////                    FeeResponsibility = string.IsNullOrWhiteSpace(student.FeeResponsibility)
////                        ? "Parent"
////                        : student.FeeResponsibility,
////                    CreatedDate = DateTime.UtcNow
////                };
////                _db.StudentCourseFees.Add(fee);
////            }
////            else
////            {
////                // The existing fee row is unique per Student/Tutor/Course.
////                // Update it to the final amount due; do not create Payment rows.
////                fee.TotalFee = payableAmount;
////                fee.CreatedDate = DateTime.UtcNow;
////            }

////            await _db.SaveChangesAsync(cancellationToken);

////            var settlement = new CourseLeaveSettlement
////            {
////                RequestGroupId = group.RequestGroupId,
////                FeeId = fee.FeeId,
////                StudentId = group.StudentId,
////                TutorId = assignedTutorId.Value,
////                CourseId = group.CourseId,
////                InitiatedByUserId = actorUserId,
////                InitiatedByRole = string.Equals(actorRole, "Student", StringComparison.OrdinalIgnoreCase)
////                    ? "Student"
////                    : "Tutor",
////                CompletedClassCount = completedRequests.Count,
////                CompletedHours = totalHours,
////                HourlyRate = hourlyRate,
////                PayableAmount = payableAmount,
////                CreatedDate = DateTime.UtcNow
////            };
////            _db.CourseLeaveSettlements.Add(settlement);

////            // Completed class rows remain intact for history. All still-open
////            // requests in this series (including queued alternative Tutors)
////            // are cancelled, so the background queue and both calendars release.
////            var activeStatuses = new[] { "Pending", "Queued", "Accepted", "Searching" };
////            var cancelledClassCount = 0;
////            foreach (var request in groupRequests)
////            {
////                if (activeStatuses.Any(status => IsStatus(request.Status, status)))
////                {
////                    request.Status = "Left";
////                    cancelledClassCount++;
////                }
////            }

////            group.Status = "Left";
////            group.CurrentRequestId = null;

////            if (plan is not null)
////            {
////                plan.Status = "Left";
////                plan.TargetEndDate = DateOnly.FromDateTime(DateTime.UtcNow);

////                var planSessions = await _db.CoursePlanSessions
////                    .Where(s => s.PlanId == plan.PlanId)
////                    .ToListAsync(cancellationToken);

////                foreach (var session in planSessions.Where(s => IsStatus(s.Status, "Scheduled")))
////                {
////                    var matchesCompletedRequest = completedRequests.Any(r =>
////                        r.ClassDate.HasValue &&
////                        r.ClassDate.Value == session.ClassDate &&
////                        TryGetClassTimeRange(r.Time, out var start, out var end) &&
////                        start == session.StartTime &&
////                        end == session.EndTime);

////                    session.Status = matchesCompletedRequest ? "Completed" : "Cancelled";
////                }
////            }

////            // These are request-specific weekly selections, not the user's
////            // master availability rows in Schedule/Student_Schedule. Removing
////            // only this group's selections releases the booked weekly slots
////            // while preserving each person's general availability.
////            var requestIds = groupRequests.Select(r => r.RequestId).ToArray();
////            if (requestIds.Length > 0)
////            {
////                var requestSlots = await _db.RequestSlots
////                    .Where(s => requestIds.Contains(s.RequestId))
////                    .ToListAsync(cancellationToken);
////                _db.RequestSlots.RemoveRange(requestSlots);
////            }

////            await _db.SaveChangesAsync(cancellationToken);
////            await transaction.CommitAsync(cancellationToken);

////            return new CourseLeaveOutcome(
////                Success: true,
////                AlreadyProcessed: false,
////                Message: "Course left successfully. The payable fee includes completed classes only.",
////                RequestGroupId: group.RequestGroupId,
////                StudentId: group.StudentId,
////                TutorId: assignedTutorId.Value,
////                CourseId: group.CourseId,
////                CompletedClasses: completedRequests.Count,
////                CompletedHours: totalHours,
////                HourlyRate: hourlyRate,
////                PayableAmount: payableAmount,
////                CancelledFutureClasses: cancelledClassCount);
////        }
////        catch (DbUpdateException ex)
////        {
////            // A concurrent request may have won the unique settlement race.
////            // Treat that as an idempotent success if its record now exists.
////            var settled = await _db.CourseLeaveSettlements
////                .AsNoTracking()
////                .SingleOrDefaultAsync(
////                    s => s.RequestGroupId == requestGroupId,
////                    cancellationToken);

////            if (settled is not null)
////                return ToAlreadyLeftOutcome(settled);

////            _logger.LogError(ex, "Could not save leave-course settlement for RequestGroup {RequestGroupId}.", requestGroupId);
////            throw;
////        }
////    }

////    private static CourseLeaveOutcome ToAlreadyLeftOutcome(CourseLeaveSettlement settlement) =>
////        new(
////            Success: true,
////            AlreadyProcessed: true,
////            Message: "This course was already left. No additional fee was calculated.",
////            RequestGroupId: settlement.RequestGroupId,
////            StudentId: settlement.StudentId,
////            TutorId: settlement.TutorId,
////            CourseId: settlement.CourseId,
////            CompletedClasses: settlement.CompletedClassCount,
////            CompletedHours: settlement.CompletedHours,
////            HourlyRate: settlement.HourlyRate,
////            PayableAmount: settlement.PayableAmount,
////            CancelledFutureClasses: 0);

////    private static bool IsStatus(string? value, string expected) =>
////        string.Equals(value, expected, StringComparison.OrdinalIgnoreCase);

////    private static bool TryGetClassHours(string? timeRange, out decimal hours)
////    {
////        hours = 0m;
////        if (!TryGetClassTimeRange(timeRange, out var start, out var end))
////            return false;

////        var duration = (end - start).TotalMinutes;
////        if (duration <= 0)
////            duration += 24 * 60;

////        if (duration <= 0 || duration > 24 * 60)
////            return false;

////        hours = (decimal)duration / 60m;
////        return true;
////    }

////    private static bool TryGetClassTimeRange(
////        string? timeRange,
////        out TimeOnly start,
////        out TimeOnly end)
////    {
////        start = default;
////        end = default;
////        if (string.IsNullOrWhiteSpace(timeRange))
////            return false;

////        var separatorIndex = timeRange.IndexOf('-');
////        if (separatorIndex <= 0 || separatorIndex >= timeRange.Length - 1)
////            return false;

////        var startText = timeRange[..separatorIndex].Trim();
////        var endText = timeRange[(separatorIndex + 1)..].Trim();

////        if (!HasAmPm(startText) && TryGetAmPm(endText, out var suffix))
////            startText = $"{startText} {suffix}";

////        if (!TimeOnly.TryParse(startText, CultureInfo.InvariantCulture, DateTimeStyles.None, out start) ||
////            !TimeOnly.TryParse(endText, CultureInfo.InvariantCulture, DateTimeStyles.None, out end))
////        {
////            return false;
////        }

////        // Resolve common shorthand such as "11:00-1:00 PM" as 11 AM–1 PM.
////        if (end <= start && !HasAmPm(timeRange[..separatorIndex]) &&
////            TryGetAmPm(endText, out var endSuffix) && endSuffix == "PM" &&
////            TimeOnly.TryParse($"{timeRange[..separatorIndex].Trim()} AM", CultureInfo.InvariantCulture, DateTimeStyles.None, out var morningStart) &&
////            TimeOnly.TryParse(endText, CultureInfo.InvariantCulture, DateTimeStyles.None, out var afternoonEnd) &&
////            afternoonEnd > morningStart)
////        {
////            start = morningStart;
////            end = afternoonEnd;
////        }

////        return true;
////    }

////    private static bool HasAmPm(string value) =>
////        value.Contains("AM", StringComparison.OrdinalIgnoreCase) ||
////        value.Contains("PM", StringComparison.OrdinalIgnoreCase);

////    private static bool TryGetAmPm(string value, out string suffix)
////    {
////        if (value.Contains("PM", StringComparison.OrdinalIgnoreCase))
////        {
////            suffix = "PM";
////            return true;
////        }

////        if (value.Contains("AM", StringComparison.OrdinalIgnoreCase))
////        {
////            suffix = "AM";
////            return true;
////        }

////        suffix = string.Empty;
////        return false;
////    }
////}

////public sealed record CourseLeaveOutcome(
////    bool Success,
////    bool AlreadyProcessed,
////    string Message,
////    int RequestGroupId,
////    int StudentId,
////    int TutorId,
////    int CourseId,
////    int CompletedClasses,
////    decimal CompletedHours,
////    decimal HourlyRate,
////    decimal PayableAmount,
////    int CancelledFutureClasses);

////public sealed class CourseLeaveException : Exception
////{
////    public CourseLeaveException(int statusCode, string message) : base(message)
////    {
////        StatusCode = statusCode;
////    }

////    public int StatusCode { get; }
////}