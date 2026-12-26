using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Data;
using System.Text.Json.Serialization;
using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

[ApiController]
[Route("api/[controller]")]
[Authorize]
public sealed class ComplaintController : ControllerBase
{
    private static readonly string[] EligibleRequestStatuses =
    {
        "Accepted", "Complete", "Completed", "Cancelled", "Rescheduled", "Missed"
    };

    private static readonly string[] ComplaintStatuses =
    {
        "Pending", "UnderReview", "Resolved", "Rejected"
    };

    private static readonly string[] ComplaintReasons =
    {
        "Misbehavior / Misconduct",
        "Unprofessional Behavior",
        "Payment Issues",
        "Attendance Issues",
        "Harassment / Inappropriate Behavior",
        "Violation of Terms and Conditions",
        "Communication Issues",
        "Other"
    };

    private readonly HouseofTutorContext _db;

    public ComplaintController(HouseofTutorContext db)
    {
        _db = db;
    }

    /// <summary>Returns the Student's Tutors or Tutor's Students from accepted or historical classes.</summary>
    [HttpGet("eligible-people")]
    [Authorize(Roles = "Student,Tutor")]
    public async Task<IActionResult> GetEligiblePeople(CancellationToken cancellationToken)
    {
        var user = await GetCurrentUserAsync(cancellationToken);
        if (user is null)
            return Unauthorized(new { success = false, message = "Invalid user token." });

        List<EligibleRequestRow> rows;
        string otherRole;

        if (string.Equals(user.Role, "Student", StringComparison.OrdinalIgnoreCase))
        {
            var studentId = await _db.Students.AsNoTracking()
                .Where(s => s.UserId == user.UserId)
                .Select(s => (int?)s.StudentId)
                .SingleOrDefaultAsync(cancellationToken);
            if (studentId is null)
                return Forbid();

            otherRole = "Tutor";
            rows = await _db.Requests.AsNoTracking()
                .Where(r => r.StudentId == studentId.Value &&
                            r.TutorId.HasValue &&
                            r.Tutor != null &&
                            r.Tutor.UserId.HasValue &&
                            r.Tutor.User != null &&
                            r.Status != null &&
                            EligibleRequestStatuses.Contains(r.Status))
                .Select(r => new EligibleRequestRow
                {
                    OtherUserId = r.Tutor!.UserId!.Value,
                    OtherName = r.Tutor.User!.FullName ?? "Tutor",
                    RequestId = r.RequestId,
                    CourseName = r.Course != null ? r.Course.CourseTitle : null,
                    ClassDate = r.ClassDate,
                    Day = r.Day,
                    Time = r.Time,
                    Status = r.Status
                })
                .ToListAsync(cancellationToken);
        }
        else if (string.Equals(user.Role, "Tutor", StringComparison.OrdinalIgnoreCase))
        {
            var tutorId = await _db.Tutors.AsNoTracking()
                .Where(t => t.UserId == user.UserId)
                .Select(t => (int?)t.TutorId)
                .SingleOrDefaultAsync(cancellationToken);
            if (tutorId is null)
                return Forbid();

            otherRole = "Student";
            rows = await _db.Requests.AsNoTracking()
                .Where(r => r.TutorId == tutorId.Value &&
                            r.StudentId.HasValue &&
                            r.Student != null &&
                            r.Student.UserId.HasValue &&
                            r.Student.User != null &&
                            r.Status != null &&
                            EligibleRequestStatuses.Contains(r.Status))
                .Select(r => new EligibleRequestRow
                {
                    OtherUserId = r.Student!.UserId!.Value,
                    OtherName = r.Student.User!.FullName ?? "Student",
                    RequestId = r.RequestId,
                    CourseName = r.Course != null ? r.Course.CourseTitle : null,
                    ClassDate = r.ClassDate,
                    Day = r.Day,
                    Time = r.Time,
                    Status = r.Status
                })
                .ToListAsync(cancellationToken);
        }
        else
        {
            return Forbid();
        }

        var people = rows
            .GroupBy(r => r.OtherUserId)
            .Select(g => new
            {
                user_id = g.Key,
                full_name = g.First().OtherName,
                role = otherRole,
                requests = g.GroupBy(r => r.RequestId)
                    .Select(rg => rg.First())
                    .OrderByDescending(r => r.ClassDate)
                    .ThenByDescending(r => r.RequestId)
                    .Select(r => new
                    {
                        request_id = r.RequestId,
                        course_name = r.CourseName,
                        class_date = r.ClassDate,
                        day = r.Day,
                        time = r.Time,
                        request_status = r.Status
                    })
                    .ToList()
            })
            .OrderBy(p => p.full_name)
            .ToList();

        return Ok(new { success = true, data = people });
    }

    /// <summary>Creates a complaint against a party with an existing or historical class relationship.</summary>
    [HttpPost]
    [Authorize(Roles = "Student,Tutor")]
    public async Task<IActionResult> SubmitComplaint(
        [FromBody] CreateComplaintRequest request,
        CancellationToken cancellationToken)
    {
        var user = await GetCurrentUserAsync(cancellationToken);
        if (user is null)
            return Unauthorized(new { success = false, message = "Invalid user token." });

        var complainantRole = NormalizeUserRole(user.Role);
        if (complainantRole is not ("Student" or "Tutor"))
            return Forbid();

        if (request is null)
            return BadRequest(new { success = false, message = "Complaint data is required." });

        var reason = ComplaintReasons.FirstOrDefault(r =>
            string.Equals(r, request.ComplaintReason?.Trim(), StringComparison.OrdinalIgnoreCase));
        if (reason is null)
            return BadRequest(new { success = false, message = "Select a valid complaint reason." });

        var description = request.ComplaintDescription?.Trim();
        if (string.IsNullOrWhiteSpace(description) || description.Length > 4000)
            return BadRequest(new { success = false, message = "Description is required and must be 4,000 characters or fewer." });

        var otherReason = request.OtherReason?.Trim();
        if (reason == "Other" && string.IsNullOrWhiteSpace(otherReason))
            return BadRequest(new { success = false, message = "Please specify the reason when selecting Other." });
        if (otherReason?.Length > 200)
            return BadRequest(new { success = false, message = "Other reason must be 200 characters or fewer." });
        if (reason != "Other")
            otherReason = null;

        if (request.AccusedUserId <= 0 || request.AccusedUserId == user.UserId)
            return BadRequest(new { success = false, message = "Select another valid user. You cannot complain against yourself." });

        var accused = await _db.Users.AsNoTracking()
            .SingleOrDefaultAsync(u => u.UserId == request.AccusedUserId, cancellationToken);
        var expectedAccusedRole = complainantRole == "Student" ? "Tutor" : "Student";
        if (accused is null || !string.Equals(accused.Role, expectedAccusedRole, StringComparison.OrdinalIgnoreCase))
            return BadRequest(new { success = false, message = $"The accused user must be an existing {expectedAccusedRole}." });

        int? studentId;
        int? tutorId;
        if (complainantRole == "Student")
        {
            studentId = await _db.Students.AsNoTracking()
                .Where(s => s.UserId == user.UserId)
                .Select(s => (int?)s.StudentId)
                .SingleOrDefaultAsync(cancellationToken);
            tutorId = await _db.Tutors.AsNoTracking()
                .Where(t => t.UserId == request.AccusedUserId)
                .Select(t => (int?)t.TutorId)
                .SingleOrDefaultAsync(cancellationToken);
        }
        else
        {
            tutorId = await _db.Tutors.AsNoTracking()
                .Where(t => t.UserId == user.UserId)
                .Select(t => (int?)t.TutorId)
                .SingleOrDefaultAsync(cancellationToken);
            studentId = await _db.Students.AsNoTracking()
                .Where(s => s.UserId == request.AccusedUserId)
                .Select(s => (int?)s.StudentId)
                .SingleOrDefaultAsync(cancellationToken);
        }

        if (studentId is null || tutorId is null)
            return BadRequest(new { success = false, message = "The Student/Tutor profile could not be found." });

        var relatedRequests = _db.Requests.AsNoTracking()
            .Where(r => r.StudentId == studentId.Value &&
                        r.TutorId == tutorId.Value &&
                        r.Status != null &&
                        EligibleRequestStatuses.Contains(r.Status));

        if (!await relatedRequests.AnyAsync(cancellationToken))
            return BadRequest(new { success = false, message = "Complaints are allowed only between users with an existing or previous class/course relationship." });

        if (request.RelatedRequestId.HasValue &&
            !await relatedRequests.AnyAsync(r => r.RequestId == request.RelatedRequestId.Value, cancellationToken))
        {
            return BadRequest(new { success = false, message = "The selected class does not belong to this Student–Tutor relationship." });
        }

        var now = DateTime.UtcNow;
        await using var transaction = await _db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);

        var duplicateExists = await _db.Complaints.AnyAsync(c =>
            c.ComplainantUserId == user.UserId &&
            c.AccusedUserId == request.AccusedUserId &&
            c.RelatedRequestId == request.RelatedRequestId &&
            c.ComplaintReason == reason &&
            c.CreatedAt >= now.AddMinutes(-5) &&
            (c.Status == "Pending" || c.Status == "UnderReview"),
            cancellationToken);
        if (duplicateExists)
            return Conflict(new { success = false, message = "A matching complaint was submitted recently. Please wait before submitting it again." });

        var complaint = new Complaint
        {
            ComplainantUserId = user.UserId,
            AccusedUserId = request.AccusedUserId,
            RelatedRequestId = request.RelatedRequestId,
            ComplaintReason = reason,
            OtherReason = otherReason,
            ComplaintDescription = description,
            Status = "Pending",
            CreatedAt = now,
            UpdatedAt = now
        };
        _db.Complaints.Add(complaint);
        await _db.SaveChangesAsync(cancellationToken);

        _db.ComplaintStatusHistories.Add(new ComplaintStatusHistory
        {
            ComplaintId = complaint.ComplaintId,
            PreviousStatus = null,
            NewStatus = "Pending",
            AdminResponse = null,
            ChangedByUserId = user.UserId,
            ChangedByRole = complainantRole,
            CreatedAt = now
        });
        await _db.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);

        return CreatedAtAction(
            nameof(GetMyComplaintDetails),
            new { id = complaint.ComplaintId },
            new
            {
                success = true,
                complaint_id = complaint.ComplaintId,
                status = complaint.Status,
                message = "Complaint submitted successfully."
            });
    }

    /// <summary>A parent writes to the admin. It is not against one person, so no user is accused.</summary>
    [HttpPost("parent")]
    [Authorize(Roles = "Parent")]
    public async Task<IActionResult> SubmitParentComplaint(
        [FromBody] ParentComplaintRequest request,
        CancellationToken cancellationToken)
    {
        var user = await GetCurrentUserAsync(cancellationToken);
        if (user is null)
            return Unauthorized(new { success = false, message = "Invalid user token." });

        var subject = request.Subject?.Trim();
        var details = request.Details?.Trim();
        if (string.IsNullOrWhiteSpace(subject) || subject.Length > 200)
            return BadRequest(new { success = false, message = "Subject is required and must be 200 characters or fewer." });
        if (details is null || details.Length < 10 || details.Length > 4000)
            return BadRequest(new { success = false, message = "Details must be between 10 and 4,000 characters." });

        var now = DateTime.UtcNow;
        await using var transaction = await _db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        if (await _db.Complaints.AnyAsync(c => c.ComplainantUserId == user.UserId && c.OtherReason == subject
                && c.CreatedAt >= now.AddMinutes(-5) && (c.Status == "Pending" || c.Status == "UnderReview"), cancellationToken))
            return Conflict(new { success = false, message = "A matching complaint was submitted recently. Please wait before submitting it again." });

        var complaint = new Complaint
        {
            ComplainantUserId = user.UserId,
            AccusedUserId = null,
            ComplaintReason = "Other",
            OtherReason = subject,
            ComplaintDescription = details,
            Status = "Pending",
            CreatedAt = now,
            UpdatedAt = now
        };
        _db.Complaints.Add(complaint);
        await _db.SaveChangesAsync(cancellationToken);
        _db.ComplaintStatusHistories.Add(new ComplaintStatusHistory
        {
            ComplaintId = complaint.ComplaintId,
            NewStatus = "Pending",
            ChangedByUserId = user.UserId,
            ChangedByRole = "Parent",
            CreatedAt = now
        });
        await _db.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);

        return CreatedAtAction(nameof(GetMyComplaintDetails), new { id = complaint.ComplaintId }, new
        {
            success = true,
            complaint_id = complaint.ComplaintId,
            status = complaint.Status,
            message = "Complaint submitted successfully."
        });
    }

    [HttpGet("my")]
    [Authorize(Roles = "Student,Tutor,Parent")]
    public async Task<IActionResult> GetMyComplaints(CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        if (userId is null)
            return Unauthorized(new { success = false, message = "Invalid user token." });

        var data = await BuildSummaryQuery()
            .Where(c => c.ComplainantUserId == userId.Value)
            .OrderByDescending(c => c.CreatedAt)
            .ToListAsync(cancellationToken);
        return Ok(new { success = true, data });
    }

    [HttpGet("my/{id:int}")]
    [Authorize(Roles = "Student,Tutor,Parent")]
    public async Task<IActionResult> GetMyComplaintDetails(int id, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        if (userId is null)
            return Unauthorized(new { success = false, message = "Invalid user token." });

        var complaint = await BuildSummaryQuery()
            .SingleOrDefaultAsync(c => c.ComplaintId == id && c.ComplainantUserId == userId.Value, cancellationToken);
        if (complaint is null)
            return NotFound(new { success = false, message = "Complaint not found." });

        var history = await BuildHistoryQuery()
            .Where(h => h.ComplaintId == id)
            .OrderBy(h => h.CreatedAt)
            .ToListAsync(cancellationToken);
        return Ok(new { success = true, complaint, history });
    }

    [HttpGet("admin")]
    [Authorize(Roles = "Admin")]
    public async Task<IActionResult> GetAllComplaints(
        [FromQuery] string? status,
        CancellationToken cancellationToken)
    {
        var query = BuildSummaryQuery(includePrivateDetails: true);
        if (!string.IsNullOrWhiteSpace(status))
        {
            var canonical = ComplaintStatuses.FirstOrDefault(s =>
                string.Equals(s, status.Trim(), StringComparison.OrdinalIgnoreCase));
            if (canonical is null)
                return BadRequest(new { success = false, message = "Invalid complaint status filter." });
            query = query.Where(c => c.Status == canonical);
        }

        var data = await query.OrderByDescending(c => c.CreatedAt).ToListAsync(cancellationToken);
        return Ok(new { success = true, data });
    }

    [HttpGet("admin/{id:int}")]
    [Authorize(Roles = "Admin")]
    public async Task<IActionResult> GetAdminComplaintDetails(int id, CancellationToken cancellationToken)
    {
        var complaint = await BuildSummaryQuery(includePrivateDetails: true)
            .SingleOrDefaultAsync(c => c.ComplaintId == id, cancellationToken);
        if (complaint is null)
            return NotFound(new { success = false, message = "Complaint not found." });

        var history = await BuildHistoryQuery()
            .Where(h => h.ComplaintId == id)
            .OrderBy(h => h.CreatedAt)
            .ToListAsync(cancellationToken);
        return Ok(new { success = true, complaint, history });
    }

    [HttpPut("admin/{id:int}/review")]
    [Authorize(Roles = "Admin")]
    public async Task<IActionResult> ReviewComplaint(
        int id,
        [FromBody] ReviewComplaintRequest request,
        CancellationToken cancellationToken)
    {
        var adminId = GetUserId();
        if (adminId is null)
            return Unauthorized(new { success = false, message = "Invalid user token." });

        if (request is null)
            return BadRequest(new { success = false, message = "Review data is required." });

        var nextStatus = ComplaintStatuses.FirstOrDefault(s =>
            string.Equals(s, request.Status?.Trim(), StringComparison.OrdinalIgnoreCase));
        if (nextStatus is null)
            return BadRequest(new { success = false, message = "Select a valid complaint status." });

        var response = request.AdminResponse?.Trim();
        if (string.IsNullOrWhiteSpace(response) || response.Length > 4000)
            return BadRequest(new { success = false, message = "Admin response is required and must be 4,000 characters or fewer." });

        var complaint = await _db.Complaints
            .SingleOrDefaultAsync(c => c.ComplaintId == id, cancellationToken);
        if (complaint is null)
            return NotFound(new { success = false, message = "Complaint not found." });

        var now = DateTime.UtcNow;
        var previousStatus = complaint.Status;
        await using var transaction = await _db.Database.BeginTransactionAsync(cancellationToken);

        complaint.Status = nextStatus;
        complaint.AdminResponse = response;
        complaint.ReviewedByUserId = adminId.Value;
        complaint.UpdatedAt = now;
        complaint.ResolvedAt = nextStatus == "Resolved" ? complaint.ResolvedAt ?? now : null;

        _db.ComplaintStatusHistories.Add(new ComplaintStatusHistory
        {
            ComplaintId = complaint.ComplaintId,
            PreviousStatus = previousStatus,
            NewStatus = nextStatus,
            AdminResponse = response,
            ChangedByUserId = adminId.Value,
            ChangedByRole = "Admin",
            CreatedAt = now
        });

        await _db.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);

        return Ok(new
        {
            success = true,
            message = "Complaint review saved.",
            complaint_id = complaint.ComplaintId,
            previous_status = previousStatus,
            status = complaint.Status,
            updated_at = complaint.UpdatedAt,
            resolved_at = complaint.ResolvedAt
        });
    }

    private IQueryable<ComplaintSummary> BuildSummaryQuery(bool includePrivateDetails = false)
    {
        var query =
            from c in _db.Complaints.AsNoTracking()
            join complainant in _db.Users.AsNoTracking() on c.ComplainantUserId equals complainant.UserId
            join accused in _db.Users.AsNoTracking() on c.AccusedUserId equals (int?)accused.UserId into accusedUsers
            from accused in accusedUsers.DefaultIfEmpty()
            join request in _db.Requests.AsNoTracking() on c.RelatedRequestId equals (int?)request.RequestId into requests
            from request in requests.DefaultIfEmpty()
            join course in _db.Courses.AsNoTracking() on request!.CourseId equals (int?)course.CourseId into courses
            from course in courses.DefaultIfEmpty()
            join reviewer in _db.Users.AsNoTracking() on c.ReviewedByUserId equals (int?)reviewer.UserId into reviewers
            from reviewer in reviewers.DefaultIfEmpty()
            select new ComplaintSummary
            {
                ComplaintId = c.ComplaintId,
                ComplainantUserId = c.ComplainantUserId,
                ComplainantName = complainant.FullName,
                ComplainantEmail = includePrivateDetails ? complainant.Email : null,
                ComplainantRole = complainant.Role,
                AccusedUserId = c.AccusedUserId,
                AccusedName = accused != null ? accused.FullName : null,
                AccusedEmail = includePrivateDetails && accused != null ? accused.Email : null,
                AccusedPhone = includePrivateDetails && accused != null ? accused.Phone : null,
                AccusedRole = accused != null ? accused.Role : null,
                RelatedRequestId = c.RelatedRequestId,
                CourseName = course != null ? course.CourseTitle : null,
                ClassDate = request != null ? request.ClassDate : null,
                ClassDay = request != null ? request.Day : null,
                ClassTime = request != null ? request.Time : null,
                RequestStatus = request != null ? request.Status : null,
                ComplaintReason = c.ComplaintReason,
                OtherReason = c.OtherReason,
                ComplaintDescription = c.ComplaintDescription,
                Status = c.Status,
                AdminResponse = c.AdminResponse,
                ReviewedByUserId = c.ReviewedByUserId,
                ReviewedByName = reviewer != null ? reviewer.FullName : null,
                CreatedAt = c.CreatedAt,
                UpdatedAt = c.UpdatedAt,
                ResolvedAt = c.ResolvedAt
            };
        return query;
    }

    private IQueryable<ComplaintHistoryItem> BuildHistoryQuery() =>
        from h in _db.ComplaintStatusHistories.AsNoTracking()
        join actor in _db.Users.AsNoTracking() on h.ChangedByUserId equals actor.UserId
        select new ComplaintHistoryItem
        {
            ComplaintStatusHistoryId = h.ComplaintStatusHistoryId,
            ComplaintId = h.ComplaintId,
            PreviousStatus = h.PreviousStatus,
            NewStatus = h.NewStatus,
            AdminResponse = h.AdminResponse,
            ChangedByUserId = h.ChangedByUserId,
            ChangedByName = actor.FullName,
            ChangedByRole = h.ChangedByRole,
            CreatedAt = h.CreatedAt
        };

    private async Task<User?> GetCurrentUserAsync(CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        return userId.HasValue
            ? await _db.Users.AsNoTracking().SingleOrDefaultAsync(u => u.UserId == userId.Value, cancellationToken)
            : null;
    }

    private int? GetUserId() =>
        int.TryParse(User.FindFirst(ClaimTypes.NameIdentifier)?.Value, out var id) ? id : null;

    private static string? NormalizeUserRole(string? role)
    {
        if (string.Equals(role, "Student", StringComparison.OrdinalIgnoreCase)) return "Student";
        if (string.Equals(role, "Tutor", StringComparison.OrdinalIgnoreCase)) return "Tutor";
        if (string.Equals(role, "Admin", StringComparison.OrdinalIgnoreCase)) return "Admin";
        return null;
    }

    private sealed class EligibleRequestRow
    {
        public int OtherUserId { get; set; }
        public string OtherName { get; set; } = "";
        public int RequestId { get; set; }
        public string? CourseName { get; set; }
        public DateOnly? ClassDate { get; set; }
        public string? Day { get; set; }
        public string? Time { get; set; }
        public string? Status { get; set; }
    }

    private sealed class ComplaintSummary
    {
        [JsonPropertyName("complaint_id")] public int ComplaintId { get; set; }
        [JsonPropertyName("complainant_user_id")] public int ComplainantUserId { get; set; }
        [JsonPropertyName("complainant_name")] public string? ComplainantName { get; set; }
        [JsonPropertyName("complainant_email")] public string? ComplainantEmail { get; set; }
        [JsonPropertyName("complainant_role")] public string? ComplainantRole { get; set; }
        [JsonPropertyName("accused_user_id")] public int? AccusedUserId { get; set; }
        [JsonPropertyName("accused_name")] public string? AccusedName { get; set; }
        [JsonPropertyName("accused_email")] public string? AccusedEmail { get; set; }
        [JsonPropertyName("accused_phone")] public string? AccusedPhone { get; set; }
        [JsonPropertyName("accused_role")] public string? AccusedRole { get; set; }
        [JsonPropertyName("related_request_id")] public int? RelatedRequestId { get; set; }
        [JsonPropertyName("course_name")] public string? CourseName { get; set; }
        [JsonPropertyName("class_date")] public DateOnly? ClassDate { get; set; }
        [JsonPropertyName("class_day")] public string? ClassDay { get; set; }
        [JsonPropertyName("class_time")] public string? ClassTime { get; set; }
        [JsonPropertyName("request_status")] public string? RequestStatus { get; set; }
        [JsonPropertyName("complaint_reason")] public string ComplaintReason { get; set; } = "";
        [JsonPropertyName("other_reason")] public string? OtherReason { get; set; }
        [JsonPropertyName("complaint_description")] public string ComplaintDescription { get; set; } = "";
        [JsonPropertyName("status")] public string Status { get; set; } = "Pending";
        [JsonPropertyName("admin_response")] public string? AdminResponse { get; set; }
        [JsonPropertyName("reviewed_by_user_id")] public int? ReviewedByUserId { get; set; }
        [JsonPropertyName("reviewed_by_name")] public string? ReviewedByName { get; set; }
        [JsonPropertyName("created_at")] public DateTime CreatedAt { get; set; }
        [JsonPropertyName("updated_at")] public DateTime UpdatedAt { get; set; }
        [JsonPropertyName("resolved_at")] public DateTime? ResolvedAt { get; set; }
    }

    private sealed class ComplaintHistoryItem
    {
        [JsonPropertyName("history_id")] public int ComplaintStatusHistoryId { get; set; }
        [JsonPropertyName("complaint_id")] public int ComplaintId { get; set; }
        [JsonPropertyName("previous_status")] public string? PreviousStatus { get; set; }
        [JsonPropertyName("new_status")] public string NewStatus { get; set; } = "";
        [JsonPropertyName("admin_response")] public string? AdminResponse { get; set; }
        [JsonPropertyName("changed_by_user_id")] public int ChangedByUserId { get; set; }
        [JsonPropertyName("changed_by_name")] public string? ChangedByName { get; set; }
        [JsonPropertyName("changed_by_role")] public string ChangedByRole { get; set; } = "";
        [JsonPropertyName("created_at")] public DateTime CreatedAt { get; set; }
    }
}

public sealed class CreateComplaintRequest
{
    [JsonPropertyName("accused_user_id")]
    [Range(1, int.MaxValue)]
    public int AccusedUserId { get; set; }

    [JsonPropertyName("related_request_id")]
    public int? RelatedRequestId { get; set; }

    [JsonPropertyName("complaint_reason")]
    [Required, StringLength(80)]
    public string? ComplaintReason { get; set; }

    [JsonPropertyName("other_reason")]
    [StringLength(200)]
    public string? OtherReason { get; set; }

    [JsonPropertyName("complaint_description")]
    [Required, StringLength(4000, MinimumLength = 10)]
    public string? ComplaintDescription { get; set; }
}

public sealed class ParentComplaintRequest
{
    [JsonPropertyName("subject")] public string? Subject { get; set; }
    [JsonPropertyName("details")] public string? Details { get; set; }
}

public sealed class ReviewComplaintRequest
{
    [JsonPropertyName("status")]
    [Required, StringLength(20)]
    public string? Status { get; set; }

    [JsonPropertyName("admin_response")]
    [Required, StringLength(4000, MinimumLength = 2)]
    public string? AdminResponse { get; set; }
}