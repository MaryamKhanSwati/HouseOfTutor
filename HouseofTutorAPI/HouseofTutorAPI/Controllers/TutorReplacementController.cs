using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Security.Claims;

namespace HouseofTutorAPI.Controllers;

// ============================================================================
// SMART TUTOR REPLACEMENT & STUDENT TRANSFER MANAGEMENT SYSTEM
//
// One controller hosting every API of the feature (route: api/TutorReplacement).
// It REUSES the existing tables (Student, Tutor, Users, Course, Request,
// Request_Group, Request_Course_Plan, Tutor_Course, Tutor_Course_Rate,
// Student_Course_Fee, Payment, Notification, Parent_Student, Schedule,
// Student_Schedule, Feedback) and adds only the two new tables created by
// TutorReplacement_Migration.sql:
//   * Tutor_Replacement_Request        (workflow + audit history)
//   * Tutor_Replacement_Class_Transfer (per-class transfer, unique per class)
//
// The existing NotificationService.CreateAsync delivers every in-app
// notification. Distances/fees reuse ExtendedRadiusPolicy + the existing
// TravelTimeService coordinate validation from the visiting-tutor search.
// ============================================================================

[Route("api/[controller]")]
[ApiController]
[Authorize]
public class TutorReplacementController : ControllerBase
{
    private static readonly string[] AllowedReasons =
    {
        "Tutor unavailable",
        "Tutor frequently cancels classes",
        "Not satisfied with teaching quality",
        "Difficulty understanding the tutor",
        "Tutor is taking a long-term leave",
        "Personal preference",
        "Other"
    };

    private static readonly string[] ActiveStatuses =
    {
        "Pending", "Under Review", "Approved", "Tutor Assignment Pending"
    };

    private readonly HouseofTutorContext db;
    private readonly NotificationService _notifications;

    public TutorReplacementController(
        HouseofTutorContext db,
        NotificationService notifications)
    {
        this.db = db;
        _notifications = notifications;
    }

    // ========================================================================
    // SHARED HELPERS
    // ========================================================================

    private bool TryGetUserId(out int userId)
    {
        userId = 0;
        var claim = User.FindFirst(ClaimTypes.NameIdentifier);
        return claim != null && int.TryParse(claim.Value, out userId);
    }

    private async Task<Student?> GetCurrentStudentAsync(int userId) =>
        await db.Students.FirstOrDefaultAsync(s => s.UserId == userId);

    private async Task<Tutor?> GetCurrentTutorAsync(int userId) =>
        await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);

    /// <summary>
    /// Mirrors the existing CourseLeaveService definition of an ACTIVE tutor
    /// assignment: an approved course plan assigned to the tutor, or at least
    /// one Accepted class with the tutor for this student + course.
    /// </summary>
    private async Task<(bool ok, int? requestGroupId, string error)>
        ResolveActiveAssignmentAsync(int studentId, int courseId, int tutorId)
    {
        var plan = await db.RequestCoursePlans
            .Include(p => p.RequestGroup)
            .Where(p =>
                p.RequestGroup.StudentId == studentId &&
                p.RequestGroup.CourseId == courseId &&
                p.ApprovedByTutorId == tutorId &&
                p.Status == "Approved")
            .OrderByDescending(p => p.ApprovedDate)
            .FirstOrDefaultAsync();

        if (plan != null)
        {
            return (true, plan.RequestGroupId, string.Empty);
        }

        var acceptedClass = await db.Requests
            .Where(r =>
                r.StudentId == studentId &&
                r.CourseId == courseId &&
                r.TutorId == tutorId &&
                r.Status == "Accepted")
            .OrderByDescending(r => r.RequestGroupId)
            .FirstOrDefaultAsync();

        if (acceptedClass != null)
        {
            return (true, acceptedClass.RequestGroupId, string.Empty);
        }

        return (false, null,
            "You do not have an active tutor assignment for this course and tutor.");
    }

    /// <summary>
    /// Loads the classes of one assignment and splits them exactly like the
    /// existing code base: superseded rows (replaced by reschedule/preschedule)
    /// are ignored, completed classes are historical and never touched, and
    /// future Accepted/Pending classes are the transferable responsibility.
    /// </summary>
    private async Task<(List<Request> live, List<Request> completed,
        List<Request> future, int totalPlanned)>
        LoadAssignmentClassesAsync(int studentId, int courseId, int tutorId, int? requestGroupId)
    {
        var query = db.Requests
            .Where(r =>
                r.StudentId == studentId &&
                r.CourseId == courseId &&
                r.TutorId == tutorId);

        if (requestGroupId.HasValue)
        {
            query = query.Where(r => r.RequestGroupId == requestGroupId);
        }

        var classes = await query.ToListAsync();

        // Same superseded-row rule as CourseLeaveService / mark-course-done.
        var supersededIds = classes
            .Where(c => c.ParentRequestId != null)
            .Select(c => c.ParentRequestId!.Value)
            .ToHashSet();

        var live = classes
            .Where(c =>
                c.Status != "Cancelled" &&
                c.Status != "Rejected" &&
                c.Status != "Expired" &&
                c.Status != "Rescheduled" &&
                !supersededIds.Contains(c.RequestId))
            .ToList();

        var completed = live.Where(c => c.Status == "Complete").ToList();

        var today = DateOnly.FromDateTime(DateTime.Now);

        var future = live
            .Where(c =>
                (c.Status == "Accepted" || c.Status == "Pending") &&
                (!c.ClassDate.HasValue || c.ClassDate.Value >= today))
            .ToList();

        int totalPlanned = live.Count;

        if (requestGroupId.HasValue)
        {
            var plan = await db.RequestCoursePlans
                .AsNoTracking()
                .FirstOrDefaultAsync(p => p.RequestGroupId == requestGroupId);

            if (plan != null && plan.TotalClasses > totalPlanned)
            {
                totalPlanned = plan.TotalClasses;
            }
        }

        return (live, completed, future, totalPlanned);
    }

    private async Task NotifyUserAsync(
        int? userId, string title, string message, string dedupeKey, int replacementId,
        int? actionIdOverride = null)
    {
        if (!userId.HasValue || userId.Value <= 0) return;

        await _notifications.CreateAsync(
            userId.Value,
            "TutorReplacement",
            title,
            message,
            dedupeKey,
            actionRoute: "/tutor-replacement",
            actionId: actionIdOverride ?? replacementId);
    }

    private async Task NotifyStudentParentsAsync(
        int studentId, string title, string message, string dedupeKey, int replacementId)
    {
        var parentUserIds = await db.ParentStudents
            .Where(p => p.StudentId == studentId && p.Status == "Active")
            .Select(p => p.ParentUserId)
            .ToListAsync();

        foreach (var parentUserId in parentUserIds)
        {
            // actionId = studentId so the parent app can open THIS child's
            // replacement screen directly from the notification.
            await NotifyUserAsync(
                parentUserId, title, message,
                $"{dedupeKey}-parent{parentUserId}", replacementId,
                actionIdOverride: studentId);
        }
    }

    private async Task NotifyAdminsAsync(
        string title, string message, string dedupeKey, int replacementId)
    {
        var adminUserIds = await db.Users
            .Where(u => u.Role == "Admin" && u.AccountStatus == "Active")
            .Select(u => u.UserId)
            .ToListAsync();

        foreach (var adminUserId in adminUserIds)
        {
            await NotifyUserAsync(
                adminUserId, title, message,
                $"{dedupeKey}-admin{adminUserId}", replacementId);
        }
    }

    private async Task<int?> GetTutorUserIdAsync(int tutorId) =>
        await db.Tutors
            .Where(t => t.TutorId == tutorId)
            .Select(t => t.UserId)
            .FirstOrDefaultAsync();

    private async Task<int?> GetStudentUserIdAsync(int studentId) =>
        await db.Students
            .Where(s => s.StudentId == studentId)
            .Select(s => s.UserId)
            .FirstOrDefaultAsync();

    /// <summary>
    /// Bulk-projects replacement request rows into API objects with all
    /// display names resolved (student, tutors, course, transferred classes).
    /// </summary>
    private async Task<List<object>> ProjectRequestsAsync(List<TutorReplacementRequest> rows)
    {
        if (rows.Count == 0) return new List<object>();

        var studentIds = rows.Select(r => r.StudentId).Distinct().ToList();
        var courseIds = rows.Select(r => r.CourseId).Distinct().ToList();
        var tutorIds = rows
            .SelectMany(r => new[] { r.CurrentTutorId, r.PreferredTutorId ?? 0, r.AssignedTutorId ?? 0 })
            .Where(id => id > 0)
            .Distinct()
            .ToList();
        var requestIds = rows.Select(r => r.ReplacementRequestId).ToList();

        var students = await db.Students.AsNoTracking()
            .Where(s => studentIds.Contains(s.StudentId))
            .Select(s => new { s.StudentId, s.UserId, s.Location })
            .ToListAsync();

        var studentUserIds = students
            .Where(s => s.UserId.HasValue)
            .Select(s => s.UserId!.Value)
            .ToList();

        var users = await db.Users.AsNoTracking()
            .Where(u => studentUserIds.Contains(u.UserId))
            .Select(u => new { u.UserId, u.FullName })
            .ToListAsync();

        var tutors = await (
            from t in db.Tutors.AsNoTracking()
            join u in db.Users.AsNoTracking() on t.UserId equals u.UserId
            where tutorIds.Contains(t.TutorId)
            select new { t.TutorId, TutorName = u.FullName, t.Qualification, t.Experience, t.TeachingMode }
        ).ToListAsync();

        var courses = await db.Courses.AsNoTracking()
            .Where(c => courseIds.Contains(c.CourseId))
            .Select(c => new { c.CourseId, c.CourseTitle })
            .ToListAsync();

        var transfers = await db.TutorReplacementClassTransfers.AsNoTracking()
            .Where(ct => requestIds.Contains(ct.ReplacementRequestId))
            .ToListAsync();

        string? StudentName(int studentId)
        {
            var st = students.FirstOrDefault(s => s.StudentId == studentId);
            if (st?.UserId == null) return null;
            return users.FirstOrDefault(u => u.UserId == st.UserId)?.FullName;
        }

        string? TutorName(int? tutorId) =>
            tutorId.HasValue
                ? tutors.FirstOrDefault(t => t.TutorId == tutorId.Value)?.TutorName
                : null;

        string? CourseTitle(int courseId) =>
            courses.FirstOrDefault(c => c.CourseId == courseId)?.CourseTitle;

        return rows.Select(r => (object)new
        {
            replacement_request_id = r.ReplacementRequestId,
            student_id = r.StudentId,
            student_name = StudentName(r.StudentId),
            course_id = r.CourseId,
            course_title = CourseTitle(r.CourseId),
            request_group_id = r.RequestGroupId,

            current_tutor_id = r.CurrentTutorId,
            current_tutor_name = TutorName(r.CurrentTutorId),
            preferred_tutor_id = r.PreferredTutorId,
            preferred_tutor_name = TutorName(r.PreferredTutorId),
            assigned_tutor_id = r.AssignedTutorId,
            assigned_tutor_name = TutorName(r.AssignedTutorId),

            reason = r.Reason,
            description = r.Description,
            status = r.Status,

            admin_remarks = r.AdminRemarks,
            reviewed_at = r.ReviewedAt,

            tutor_response = r.TutorResponse,
            tutor_response_at = r.TutorResponseAt,
            tutor_reject_reason = r.TutorRejectReason,

            total_classes = r.TotalClasses,
            completed_classes = r.CompletedClasses,
            remaining_classes = r.RemainingClasses,
            transferred_classes = r.TransferredClasses,

            previous_hourly_rate = r.PreviousHourlyRate,
            new_hourly_rate = r.NewHourlyRate,
            fee_difference = r.FeeDifference,
            financial_status = r.FinancialStatus,
            financial_reviewed_at = r.FinancialReviewedAt,
            financial_remarks = r.FinancialRemarks,

            request_date = r.RequestDate,
            approval_date = r.ApprovalDate,
            transfer_date = r.TransferDate,

            transferred_class_ids = transfers
                .Where(ct => ct.ReplacementRequestId == r.ReplacementRequestId)
                .Select(ct => ct.ClassRequestId)
                .ToList()
        }).ToList();
    }

    // ========================================================================
    // 1. STUDENT: CREATE REPLACEMENT REQUEST
    // POST /api/TutorReplacement/request
    // ========================================================================

    [Authorize(Roles = "Student")]
    [HttpPost("request")]
    public async Task<IActionResult> CreateReplacementRequest(
        [FromBody] CreateReplacementRequestDto dto)
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            if (dto == null || dto.courseId <= 0 || dto.currentTutorId <= 0)
                return BadRequest(new { message = "Course and current tutor are required." });

            var student = await GetCurrentStudentAsync(userId);
            if (student == null)
                return Unauthorized(new { message = "Student account not found." });

            // Reason must be one of the allowed reasons.
            string reason = dto.reason?.Trim() ?? string.Empty;
            if (!AllowedReasons.Contains(reason))
            {
                return BadRequest(new
                {
                    message = "Please select a valid replacement reason.",
                    allowed_reasons = AllowedReasons
                });
            }

            if (dto.description?.Length > 1000)
                return BadRequest(new { message = "Description cannot exceed 1000 characters." });

            // BUSINESS RULE 1: active tutor assignment required.
            var assignment = await ResolveActiveAssignmentAsync(
                student.StudentId, dto.courseId, dto.currentTutorId);

            if (!assignment.ok)
                return BadRequest(new { message = assignment.error });

            // BUSINESS RULE 2: one active request per assignment.
            bool hasActiveRequest = await db.TutorReplacementRequests.AnyAsync(r =>
                r.StudentId == student.StudentId &&
                r.CourseId == dto.courseId &&
                r.CurrentTutorId == dto.currentTutorId &&
                ActiveStatuses.Contains(r.Status));

            if (hasActiveRequest)
            {
                return BadRequest(new
                {
                    message = "You already have an active replacement request for this tutor and course."
                });
            }

            // Optional preferred replacement tutor must be suitable
            // (rules 3/4: verified, approved, active, teaches the subject,
            // and never the current tutor).
            if (dto.preferredTutorId.HasValue)
            {
                var preferredCheck = await ValidateReplacementTutorAsync(
                    dto.preferredTutorId.Value, dto.courseId, dto.currentTutorId);

                if (!preferredCheck.ok)
                    return BadRequest(new { message = preferredCheck.error });
            }

            var entity = new TutorReplacementRequest
            {
                StudentId = student.StudentId,
                CourseId = dto.courseId,
                RequestGroupId = assignment.requestGroupId,
                CurrentTutorId = dto.currentTutorId,
                PreferredTutorId = dto.preferredTutorId,
                Reason = reason,
                Description = string.IsNullOrWhiteSpace(dto.description)
                    ? null
                    : dto.description.Trim(),
                Status = "Pending",
                TransferredClasses = 0,
                RequestDate = DateTime.UtcNow
            };

            db.TutorReplacementRequests.Add(entity);
            await db.SaveChangesAsync();

            string courseTitle = await db.Courses
                .Where(c => c.CourseId == dto.courseId)
                .Select(c => c.CourseTitle ?? "your course")
                .FirstOrDefaultAsync() ?? "your course";

            // NOTIFICATIONS: student, parent(s), previous tutor (section 10).
            await NotifyUserAsync(
                student.UserId,
                "Replacement request submitted",
                $"Your tutor replacement request for {courseTitle} is Pending review by Admin.",
                $"tutor-replacement-{entity.ReplacementRequestId}-submitted-student",
                entity.ReplacementRequestId);

            await NotifyStudentParentsAsync(
                student.StudentId,
                "Child's tutor replacement request submitted",
                $"A tutor replacement request for {courseTitle} was submitted and is Pending review.",
                $"tutor-replacement-{entity.ReplacementRequestId}-submitted",
                entity.ReplacementRequestId);

            await NotifyUserAsync(
                await GetTutorUserIdAsync(dto.currentTutorId),
                "Student replacement request submitted",
                $"A student requested a tutor replacement for {courseTitle}. Reason: {reason}.",
                $"tutor-replacement-{entity.ReplacementRequestId}-submitted-tutor",
                entity.ReplacementRequestId);

            await NotifyAdminsAsync(
                "New tutor replacement request",
                $"A tutor replacement request for {courseTitle} is waiting for review.",
                $"tutor-replacement-{entity.ReplacementRequestId}-submitted",
                entity.ReplacementRequestId);

            return Ok(new
            {
                message = "Tutor replacement request created with Pending status.",
                replacement_request_id = entity.ReplacementRequestId,
                status = entity.Status
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new
            {
                message = "Unable to create the replacement request.",
                error = ex.Message
            });
        }
    }

    private async Task<(bool ok, string error)> ValidateReplacementTutorAsync(
        int tutorId, int courseId, int currentTutorId)
    {
        if (tutorId == currentTutorId)
            return (false, "The replacement tutor must be different from your current tutor.");

        var tutor = await db.Tutors.AsNoTracking()
            .FirstOrDefaultAsync(t => t.TutorId == tutorId);

        if (tutor == null)
            return (false, "Replacement tutor not found.");

        // Rule 3: verified, approved and active profile.
        bool userActive = await db.Users.AsNoTracking()
            .AnyAsync(u => u.UserId == tutor.UserId && u.AccountStatus == "Active");

        if ((tutor.Status != "Approved" && tutor.Status != "Active") || !userActive)
            return (false, "The selected replacement tutor is not approved and active.");

        // Rule 4: must teach the required subject.
        bool teachesCourse = await db.TutorCourses.AsNoTracking()
            .AnyAsync(tc => tc.TutorId == tutorId && tc.CourseId == courseId &&
                            tc.GradeVerificationStatus == "Verified");

        if (!teachesCourse)
            return (false, "The selected replacement tutor does not teach this subject.");

        bool hasRate = await db.TutorCourseRates.AsNoTracking()
            .AnyAsync(r => r.TutorId == tutorId && r.CourseId == courseId);

        if (!hasRate)
            return (false, "The selected replacement tutor has no approved fee for this subject.");

        return (true, string.Empty);
    }

    // ========================================================================
    // 2. STUDENT: MY REPLACEMENT REQUESTS
    // GET /api/TutorReplacement/my-requests
    // ========================================================================

    [Authorize(Roles = "Student")]
    [HttpGet("my-requests")]
    public async Task<IActionResult> GetMyReplacementRequests()
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            var student = await GetCurrentStudentAsync(userId);
            if (student == null)
                return Unauthorized(new { message = "Student account not found." });

            var rows = await db.TutorReplacementRequests.AsNoTracking()
                .Where(r => r.StudentId == student.StudentId)
                .OrderByDescending(r => r.RequestDate)
                .ToListAsync();

            return Ok(new
            {
                total = rows.Count,
                requests = await ProjectRequestsAsync(rows)
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to load your replacement requests.", error = ex.Message });
        }
    }

    // ========================================================================
    // 3. STUDENT: CANCEL A PENDING REQUEST
    // PUT /api/TutorReplacement/cancel/{id}
    // ========================================================================

    [Authorize(Roles = "Student")]
    [HttpPut("cancel/{id:int}")]
    public async Task<IActionResult> CancelReplacementRequest(int id)
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            var student = await GetCurrentStudentAsync(userId);
            if (student == null)
                return Unauthorized(new { message = "Student account not found." });

            var entity = await db.TutorReplacementRequests
                .FirstOrDefaultAsync(r =>
                    r.ReplacementRequestId == id &&
                    r.StudentId == student.StudentId);

            if (entity == null)
                return NotFound(new { message = "Replacement request not found." });

            if (entity.Status != "Pending")
                return BadRequest(new { message = "Only Pending requests can be cancelled." });

            entity.Status = "Cancelled";
            await db.SaveChangesAsync();

            await NotifyUserAsync(
                await GetTutorUserIdAsync(entity.CurrentTutorId),
                "Replacement request cancelled",
                "A tutor replacement request related to one of your students was cancelled by the student.",
                $"tutor-replacement-{id}-cancelled-tutor",
                id);

            return Ok(new { message = "Replacement request cancelled.", status = entity.Status });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to cancel the request.", error = ex.Message });
        }
    }

    // ========================================================================
    // 4. STUDENT: SELECT / CHANGE PREFERRED REPLACEMENT TUTOR
    // PUT /api/TutorReplacement/select-tutor/{id}
    //
    // Used when the student picks another suitable tutor after the assigned
    // tutor rejected the assignment (section 4), or changes the preferred
    // tutor while the request is still Pending / Under Review.
    // ========================================================================

    [Authorize(Roles = "Student")]
    [HttpPut("select-tutor/{id:int}")]
    public async Task<IActionResult> SelectReplacementTutor(
        int id, [FromBody] SelectReplacementTutorDto dto)
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            var student = await GetCurrentStudentAsync(userId);
            if (student == null)
                return Unauthorized(new { message = "Student account not found." });

            if (dto == null || dto.tutorId <= 0)
                return BadRequest(new { message = "A replacement tutor is required." });

            var entity = await db.TutorReplacementRequests
                .FirstOrDefaultAsync(r =>
                    r.ReplacementRequestId == id &&
                    r.StudentId == student.StudentId);

            if (entity == null)
                return NotFound(new { message = "Replacement request not found." });

            bool selectingAfterRejection =
                entity.Status == "Tutor Assignment Pending" &&
                !entity.AssignedTutorId.HasValue;

            bool changingPreference =
                entity.Status == "Pending" || entity.Status == "Under Review";

            if (!selectingAfterRejection && !changingPreference)
                return BadRequest(new { message = "This request cannot accept a tutor selection right now." });

            var check = await ValidateReplacementTutorAsync(
                dto.tutorId, entity.CourseId, entity.CurrentTutorId);

            if (!check.ok)
                return BadRequest(new { message = check.error });

            entity.PreferredTutorId = dto.tutorId;

            if (selectingAfterRejection)
            {
                // Send the assignment request to the newly selected tutor.
                entity.AssignedTutorId = dto.tutorId;
                entity.TutorResponse = null;
                entity.TutorResponseAt = null;
                entity.TutorRejectReason = null;
            }

            await db.SaveChangesAsync();

            if (selectingAfterRejection)
            {
                await NotifyUserAsync(
                    await GetTutorUserIdAsync(dto.tutorId),
                    "New student assignment request",
                    "A student selected you as their replacement tutor. Please accept or reject the assignment.",
                    $"tutor-replacement-{id}-assign-{dto.tutorId}-studentpick",
                    id);
            }

            return Ok(new
            {
                message = selectingAfterRejection
                    ? "The new tutor has been sent your assignment request."
                    : "Your preferred replacement tutor was updated.",
                preferred_tutor_id = entity.PreferredTutorId,
                assigned_tutor_id = entity.AssignedTutorId,
                status = entity.Status
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to select the tutor.", error = ex.Message });
        }
    }

    // ========================================================================
    // 5. SMART REPLACEMENT TUTOR RECOMMENDATION (student + admin)
    // GET /api/TutorReplacement/recommendations?courseId=&currentTutorId=&studentId=
    //
    // Students call it without studentId (own recommendations); Admin passes
    // studentId to get recommendations for any student (section 2 + 3).
    // ========================================================================

    [HttpGet("recommendations")]
    public async Task<IActionResult> GetRecommendations(
        [FromQuery] int courseId,
        [FromQuery] int currentTutorId,
        [FromQuery] int? studentId = null)
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            Student? student;

            if (User.IsInRole("Admin") && studentId.HasValue)
            {
                student = await db.Students.AsNoTracking()
                    .FirstOrDefaultAsync(s => s.StudentId == studentId.Value);
            }
            else if (User.IsInRole("Student"))
            {
                student = await GetCurrentStudentAsync(userId);
            }
            else
            {
                return Forbid();
            }

            if (student == null)
                return NotFound(new { message = "Student not found." });

            if (courseId <= 0 || currentTutorId <= 0)
                return BadRequest(new { message = "Course and current tutor are required." });

            var recommendations = await BuildRecommendationsAsync(
                student, courseId, currentTutorId);

            return Ok(new
            {
                course_id = courseId,
                current_tutor_id = currentTutorId,
                student_location_available =
                    TravelTimeService.IsValidCoordinate(student.Latitude, student.Longitude),
                total = recommendations.Count,
                recommendations
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to build recommendations.", error = ex.Message });
        }
    }

    /// <summary>
    /// The smart recommendation engine (section 2). Considers: subject
    /// compatibility, qualification, experience, ratings/feedback, fee,
    /// availability/schedule, distance (with the existing extended-radius
    /// rules for Visiting tutors), teaching mode, workload and
    /// approved/active status. The student's current tutor is excluded.
    /// </summary>
    private async Task<List<object>> BuildRecommendationsAsync(
        Student student, int courseId, int currentTutorId)
    {
        // Candidate tutors: approved + active, teaching this course, with a fee.
        var candidates = await (
            from tc in db.TutorCourses.AsNoTracking()
            join t in db.Tutors.AsNoTracking() on tc.TutorId equals t.TutorId
            join u in db.Users.AsNoTracking() on t.UserId equals u.UserId
            join tcr in db.TutorCourseRates.AsNoTracking()
                on new { tc.TutorId, tc.CourseId } equals new { tcr.TutorId, tcr.CourseId }
            where tc.CourseId == courseId &&
                  t.TutorId != currentTutorId &&
                  tc.GradeVerificationStatus == "Verified" &&
                  (t.Status == "Approved" || t.Status == "Active") &&
                  u.AccountStatus == "Active"
            select new
            {
                t.TutorId,
                Tutor = t,
                TutorName = u.FullName,
                tc.Institute,
                tc.Grade,
                tc.LabCompleted,
                HourlyRate = tcr.HourlyRate
            }
        ).ToListAsync();

        if (candidates.Count == 0) return new List<object>();

        var tutorIds = candidates.Select(c => c.TutorId).ToList();

        // Ratings for this course (existing Feedback table).
        var ratings = await db.Feedbacks.AsNoTracking()
            .Where(f =>
                f.FeedbackBy == "Student" &&
                f.CourseId == courseId &&
                f.TutorId.HasValue &&
                tutorIds.Contains(f.TutorId.Value) &&
                f.Rating.HasValue)
            .GroupBy(f => f.TutorId!.Value)
            .Select(g => new { TutorId = g.Key, Avg = g.Average(x => x.Rating!.Value), Count = g.Count() })
            .ToListAsync();

        var ratingsLookup = ratings.ToDictionary(r => r.TutorId, r => r);

        // Workload: number of currently Accepted (active) classes per tutor.
        var workloads = await db.Requests.AsNoTracking()
            .Where(r => r.TutorId.HasValue && tutorIds.Contains(r.TutorId.Value) && r.Status == "Accepted")
            .GroupBy(r => r.TutorId!.Value)
            .Select(g => new { TutorId = g.Key, Load = g.Count() })
            .ToListAsync();

        var workloadLookup = workloads.ToDictionary(w => w.TutorId, w => w.Load);

        // Schedules (existing Schedule / Student_Schedule tables).
        var tutorSchedules = await db.Schedules.AsNoTracking()
            .Where(s => s.TutorId.HasValue && tutorIds.Contains(s.TutorId.Value))
            .Select(s => new { TutorId = s.TutorId!.Value, s.Day, s.Time })
            .ToListAsync();

        var studentSchedules = await db.StudentSchedules.AsNoTracking()
            .Where(s => s.StudentId == student.StudentId)
            .Select(s => new { s.Day, s.Time })
            .ToListAsync();

        // Subjects offered per tutor (all approved courses they teach).
        var subjects = await (
            from tc in db.TutorCourses.AsNoTracking()
            join c in db.Courses.AsNoTracking() on tc.CourseId equals c.CourseId
            where tutorIds.Contains(tc.TutorId) && tc.GradeVerificationStatus == "Verified"
            select new { tc.TutorId, c.CourseTitle }
        ).ToListAsync();

        bool studentHasLocation =
            TravelTimeService.IsValidCoordinate(student.Latitude, student.Longitude);

        var results = new List<(double score, object payload)>();

        // Fee range for inverse-fee scoring among candidates.
        decimal maxFee = candidates.Max(c => c.HourlyRate);
        decimal minFee = candidates.Min(c => c.HourlyRate);

        foreach (var c in candidates)
        {
            bool isVisiting = string.Equals(
                c.Tutor.TeachingMode, "Visiting", StringComparison.OrdinalIgnoreCase);

            // ---- DISTANCE / RADIUS (existing extended-radius rules) ----
            double? straightLineKm = null;
            RadiusMatchType radiusMatch = RadiusMatchType.UnknownLocation;

            bool tutorHasLocation = TravelTimeService.IsValidCoordinate(
                c.Tutor.Latitude, c.Tutor.Longitude);

            if (isVisiting && studentHasLocation && tutorHasLocation)
            {
                straightLineKm = ExtendedRadiusPolicy.CalculateDistanceKm(
                    student.Latitude!.Value, student.Longitude!.Value,
                    c.Tutor.Latitude!.Value, c.Tutor.Longitude!.Value);

                radiusMatch = ExtendedRadiusPolicy.EvaluateMatch(
                    c.Tutor.TeachingMode,
                    c.Tutor.TeachOutsideRadius,
                    c.Tutor.Radius,
                    c.Tutor.MaximumExtendedRadius,
                    straightLineKm);

                // Visiting tutors who cannot reach the student (beyond
                // normal AND extended radius) are never recommended
                // (rule 18 - never assign an unsuitable tutor).
                if (radiusMatch == RadiusMatchType.OutsideAllRadii)
                {
                    continue;
                }
            }

            // ---- EFFECTIVE FEE (same server-side rule as search) ----
            decimal feeMultiplier = ExtendedRadiusPolicy.GetFeeMultiplier(radiusMatch);
            decimal effectiveRate = c.HourlyRate * feeMultiplier;

            // ---- AVAILABILITY (common weekly slots with the student) ----
            var slots = tutorSchedules
                .Where(s => s.TutorId == c.TutorId)
                .ToList();

            var commonSlots = new List<object>();
            var seen = new HashSet<string>();

            foreach (var ts in slots)
            {
                foreach (var ss in studentSchedules)
                {
                    if (NormDay(ts.Day) == NormDay(ss.Day) &&
                        NormTime(ts.Time) == NormTime(ss.Time))
                    {
                        string key = NormDay(ts.Day) + "|" + NormTime(ts.Time);
                        if (seen.Add(key))
                        {
                            commonSlots.Add(new { day = ts.Day, time = ts.Time });
                        }
                    }
                }
            }

            // Rule: tutors must have available schedules for the student's
            // required timings (only enforced when the student HAS timings).
            if (studentSchedules.Count > 0 && commonSlots.Count == 0)
            {
                continue;
            }

            // ---- RATINGS ----
            ratingsLookup.TryGetValue(c.TutorId, out var rating);
            double avgRating = rating != null ? Math.Round((double)rating.Avg, 1) : 0;
            int reviewCount = rating?.Count ?? 0;

            // ---- WORKLOAD ----
            int workload = workloadLookup.TryGetValue(c.TutorId, out var load) ? load : 0;

            // ---- RECOMMENDATION SCORE (0-100) ----
            double ratingScore = (avgRating / 5.0) * 30.0;

            double feeScore;
            if (maxFee == minFee) feeScore = 15.0;
            else feeScore = (double)((maxFee - effectiveRate) / (maxFee - minFee)) * 15.0;
            if (feeScore < 0) feeScore = 0;

            double distanceScore;
            if (!isVisiting) distanceScore = 20.0;              // non-visiting: neutral
            else if (!straightLineKm.HasValue) distanceScore = 8.0; // unknown distance
            else
            {
                double reach = c.Tutor.MaximumExtendedRadius ?? (double)(c.Tutor.Radius ?? 0);
                if (reach <= 0) reach = 1;
                distanceScore = Math.Max(0, 1 - (straightLineKm.Value / reach)) * 20.0;
            }

            double experienceScore = Math.Min(c.Tutor.Experience ?? 0, 10) / 10.0 * 10.0;

            double availabilityScore = studentSchedules.Count == 0
                ? 9.0
                : Math.Min(commonSlots.Count, 3) / 3.0 * 15.0;

            double workloadScore = (1 - Math.Min(workload, 10) / 10.0) * 10.0;

            double score = Math.Round(
                ratingScore + feeScore + distanceScore +
                experienceScore + availabilityScore + workloadScore, 1);

            string radiusMatchText = radiusMatch switch
            {
                RadiusMatchType.WithinNormalRadius => "normal",
                RadiusMatchType.WithinExtendedRadius => "extended",
                RadiusMatchType.UnknownLocation => "unknown_location",
                _ => "outside"
            };

            var payload = new
            {
                tutor_id = c.TutorId,
                tutor_name = c.TutorName,
                profile_picture_url = (string?)null, // schema has no picture column; app draws initials avatar
                qualification = c.Tutor.Qualification,
                experience = c.Tutor.Experience,
                teaching_mode = c.Tutor.TeachingMode,
                institute = c.Institute,
                grade = c.Grade,
                lab_completed = c.LabCompleted,
                subjects_offered = subjects
                    .Where(su => su.TutorId == c.TutorId)
                    .Select(su => su.CourseTitle)
                    .ToList(),

                average_rating = avgRating,
                total_reviews = reviewCount,

                // Effective fee for THIS student's location (extended
                // teaching radius rules applied server-side).
                hourly_rate = effectiveRate,
                normal_hourly_rate = c.HourlyRate,
                fee_multiplier = feeMultiplier,
                is_urgent_tutor = radiusMatch == RadiusMatchType.WithinExtendedRadius,
                urgent_label = radiusMatch == RadiusMatchType.WithinExtendedRadius
                    ? ExtendedRadiusPolicy.UrgentMatchLabel
                    : null,

                distance_km = straightLineKm.HasValue
                    ? Math.Round(straightLineKm.Value, 2)
                    : (double?)null,
                radius_match = radiusMatchText,
                is_location_available = tutorHasLocation,

                available_slots = commonSlots,
                active_class_load = workload,
                recommendation_score = score
            };

            results.Add((score, payload));
        }

        // Most suitable tutors first (section 2).
        return results
            .OrderByDescending(r => r.score)
            .Select(r => r.payload)
            .ToList();
    }

    private static string NormDay(string? day)
    {
        if (string.IsNullOrWhiteSpace(day)) return string.Empty;
        string d = day.Trim().ToLowerInvariant();
        if (d.StartsWith("mon")) return "monday";
        if (d.StartsWith("tue")) return "tuesday";
        if (d.StartsWith("wed")) return "wednesday";
        if (d.StartsWith("thu")) return "thursday";
        if (d.StartsWith("fri")) return "friday";
        if (d.StartsWith("sat")) return "saturday";
        if (d.StartsWith("sun")) return "sunday";
        return d;
    }

    private static string NormTime(string? time) =>
        string.IsNullOrWhiteSpace(time)
            ? string.Empty
            : string.Join(" ", time.Trim().ToLowerInvariant()
                .Split(' ', StringSplitOptions.RemoveEmptyEntries));

    // ========================================================================
    // 6. ADMIN: LIST ALL REPLACEMENT REQUESTS
    // GET /api/TutorReplacement/admin/requests?status=
    // ========================================================================

    [Authorize(Roles = "Admin")]
    [HttpGet("admin/requests")]
    public async Task<IActionResult> AdminGetReplacementRequests([FromQuery] string? status = null)
    {
        try
        {
            var query = db.TutorReplacementRequests.AsNoTracking().AsQueryable();

            if (!string.IsNullOrWhiteSpace(status))
            {
                query = query.Where(r => r.Status == status.Trim());
            }

            var rows = await query
                .OrderByDescending(r => r.RequestDate)
                .ToListAsync();

            return Ok(new
            {
                total = rows.Count,
                requests = await ProjectRequestsAsync(rows)
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to load replacement requests.", error = ex.Message });
        }
    }

    // ========================================================================
    // 7. ADMIN: REQUEST DETAIL (incl. tutor history + remaining classes)
    // GET /api/TutorReplacement/admin/request/{id}
    // ========================================================================

    [Authorize(Roles = "Admin")]
    [HttpGet("admin/request/{id:int}")]
    public async Task<IActionResult> AdminGetReplacementDetail(int id)
    {
        try
        {
            var entity = await db.TutorReplacementRequests.AsNoTracking()
                .FirstOrDefaultAsync(r => r.ReplacementRequestId == id);

            if (entity == null)
                return NotFound(new { message = "Replacement request not found." });

            var projected = await ProjectRequestsAsync(new List<TutorReplacementRequest> { entity });

            // Class/attendance history + remaining classes of the assignment
            // (existing Request rows - nothing is recalculated or changed).
            var classes = await LoadAssignmentClassesAsync(
                entity.StudentId, entity.CourseId, entity.CurrentTutorId, entity.RequestGroupId);

            var completedDates = classes.completed
                .Where(c => c.ClassDate.HasValue)
                .OrderBy(c => c.ClassDate)
                .Select(c => new { c.RequestId, c.ClassDate, c.Day, c.Time, c.Status })
                .ToList();

            var futureClasses = classes.future
                .OrderBy(c => c.ClassDate)
                .Select(c => new { c.RequestId, c.ClassDate, c.Day, c.Time, c.Status })
                .ToList();

            var student = await db.Students.AsNoTracking()
                .FirstOrDefaultAsync(s => s.StudentId == entity.StudentId);

            var recommendations = student == null
                ? new List<object>()
                : await BuildRecommendationsAsync(student, entity.CourseId, entity.CurrentTutorId);

            // Previous replacement requests of this student (section 3).
            var previousRows = await db.TutorReplacementRequests.AsNoTracking()
                .Where(r => r.StudentId == entity.StudentId &&
                            r.ReplacementRequestId != id)
                .OrderByDescending(r => r.RequestDate)
                .ToListAsync();

            return Ok(new
            {
                request = projected.First(),

                assignment_summary = new
                {
                    total_classes = classes.totalPlanned,
                    completed_classes = classes.completed.Count,
                    remaining_classes = Math.Max(0, classes.totalPlanned - classes.completed.Count),
                    future_class_rows = classes.future.Count
                },

                completed_class_history = completedDates,
                future_classes = futureClasses,

                recommendations,
                previous_requests = await ProjectRequestsAsync(previousRows)
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to load the request details.", error = ex.Message });
        }
    }

    // ========================================================================
    // 8. ADMIN: REVIEW (Under Review / Approved / Rejected)
    // PUT /api/TutorReplacement/admin/review/{id}
    // ========================================================================

    [Authorize(Roles = "Admin")]
    [HttpPut("admin/review/{id:int}")]
    public async Task<IActionResult> AdminReviewReplacement(
        int id, [FromBody] AdminReviewReplacementDto dto)
    {
        try
        {
            if (!TryGetUserId(out int adminUserId))
                return Unauthorized(new { message = "Invalid token." });

            if (dto == null || string.IsNullOrWhiteSpace(dto.decision))
                return BadRequest(new { message = "A decision is required." });

            string decision = dto.decision.Trim();

            var entity = await db.TutorReplacementRequests
                .FirstOrDefaultAsync(r => r.ReplacementRequestId == id);

            if (entity == null)
                return NotFound(new { message = "Replacement request not found." });

            if (entity.Status == "Completed" || entity.Status == "Cancelled" || entity.Status == "Rejected")
                return BadRequest(new { message = $"This request is already {entity.Status}." });

            string courseTitle = await db.Courses
                .Where(c => c.CourseId == entity.CourseId)
                .Select(c => c.CourseTitle ?? "the course")
                .FirstOrDefaultAsync() ?? "the course";

            // ---------------- UNDER REVIEW ----------------
            if (decision.Equals("Under Review", StringComparison.OrdinalIgnoreCase))
            {
                entity.Status = "Under Review";
                entity.ReviewedByUserId = adminUserId;
                entity.ReviewedAt = DateTime.UtcNow;
                if (!string.IsNullOrWhiteSpace(dto.adminRemarks))
                    entity.AdminRemarks = dto.adminRemarks.Trim();

                await db.SaveChangesAsync();

                await NotifyUserAsync(
                    await GetStudentUserIdAsync(entity.StudentId),
                    "Replacement request under review",
                    $"Your tutor replacement request for {courseTitle} is now Under Review by Admin.",
                    $"tutor-replacement-{id}-underreview-student",
                    id);

                return Ok(new { message = "Request marked as Under Review.", status = entity.Status });
            }

            // ---------------- REJECTED ----------------
            if (decision.Equals("Rejected", StringComparison.OrdinalIgnoreCase))
            {
                // Section 3: an explanation is required when rejecting.
                if (string.IsNullOrWhiteSpace(dto.adminRemarks))
                    return BadRequest(new { message = "An explanation is required when rejecting a request." });

                entity.Status = "Rejected";
                entity.AdminRemarks = dto.adminRemarks.Trim();
                entity.ReviewedByUserId = adminUserId;
                entity.ReviewedAt = DateTime.UtcNow;

                await db.SaveChangesAsync();

                string msg = $"Your tutor replacement request for {courseTitle} was rejected. Reason: {entity.AdminRemarks}";

                await NotifyUserAsync(
                    await GetStudentUserIdAsync(entity.StudentId),
                    "Replacement request rejected", msg,
                    $"tutor-replacement-{id}-rejected-student", id);

                await NotifyStudentParentsAsync(
                    entity.StudentId,
                    "Child's replacement request rejected", msg,
                    $"tutor-replacement-{id}-rejected", id);

                await NotifyUserAsync(
                    await GetTutorUserIdAsync(entity.CurrentTutorId),
                    "Replacement request rejected",
                    $"The tutor replacement request for {courseTitle} was rejected by Admin.",
                    $"tutor-replacement-{id}-rejected-tutor", id);

                return Ok(new { message = "Request rejected.", status = entity.Status });
            }

            // ---------------- APPROVED ----------------
            if (decision.Equals("Approved", StringComparison.OrdinalIgnoreCase))
            {
                // Determine the replacement tutor: Admin's explicit choice,
                // otherwise the student's preferred tutor (section 3).
                int? newTutorId = dto.assignedTutorId ?? entity.PreferredTutorId;

                // Rule 18: never assign an unsuitable tutor - if none is
                // available, inform Admin/student instead.
                if (!newTutorId.HasValue || newTutorId.Value <= 0)
                {
                    return BadRequest(new
                    {
                        message = "No replacement tutor selected. Select an alternative tutor to approve this request."
                    });
                }

                var check = await ValidateReplacementTutorAsync(
                    newTutorId.Value, entity.CourseId, entity.CurrentTutorId);

                if (!check.ok)
                    return BadRequest(new { message = check.error });

                // Snapshot classes + fees at approval time (re-verified at
                // transfer time inside the transaction).
                var classes = await LoadAssignmentClassesAsync(
                    entity.StudentId, entity.CourseId, entity.CurrentTutorId, entity.RequestGroupId);

                int totalClasses = classes.totalPlanned;
                int completedClasses = classes.completed.Count;
                int remainingClasses = Math.Max(0, totalClasses - completedClasses);

                decimal? previousRate = await db.TutorCourseRates.AsNoTracking()
                    .Where(r => r.TutorId == entity.CurrentTutorId && r.CourseId == entity.CourseId)
                    .Select(r => (decimal?)r.HourlyRate)
                    .FirstOrDefaultAsync();

                decimal? newRate = await db.TutorCourseRates.AsNoTracking()
                    .Where(r => r.TutorId == newTutorId.Value && r.CourseId == entity.CourseId)
                    .Select(r => (decimal?)r.HourlyRate)
                    .FirstOrDefaultAsync();

                decimal? feeDifference = (previousRate.HasValue && newRate.HasValue)
                    ? (newRate.Value - previousRate.Value) * remainingClasses
                    : (decimal?)null;

                entity.AssignedTutorId = newTutorId.Value;
                entity.Status = "Tutor Assignment Pending";
                entity.AdminRemarks = string.IsNullOrWhiteSpace(dto.adminRemarks)
                    ? entity.AdminRemarks
                    : dto.adminRemarks.Trim();
                entity.ReviewedByUserId = adminUserId;
                entity.ReviewedAt = DateTime.UtcNow;
                entity.ApprovalDate = DateTime.UtcNow;
                entity.TutorResponse = null;
                entity.TutorResponseAt = null;
                entity.TutorRejectReason = null;

                entity.TotalClasses = totalClasses;
                entity.CompletedClasses = completedClasses;
                entity.RemainingClasses = remainingClasses;
                entity.PreviousHourlyRate = previousRate;
                entity.NewHourlyRate = newRate;
                entity.FeeDifference = feeDifference;
                entity.FinancialStatus = (feeDifference.HasValue && feeDifference.Value != 0)
                    ? "Pending Approval"
                    : "None";

                await db.SaveChangesAsync();

                // Notify the replacement tutor (assignment request), the
                // student, the parents and the previous tutor (section 10).
                await NotifyUserAsync(
                    await GetTutorUserIdAsync(newTutorId.Value),
                    "New student assignment request",
                    $"You have been selected as the replacement tutor for {courseTitle}. Please accept or reject the assignment.",
                    $"tutor-replacement-{id}-assign-{newTutorId.Value}",
                    id);

                await NotifyUserAsync(
                    await GetStudentUserIdAsync(entity.StudentId),
                    "Replacement request approved",
                    $"Your tutor replacement request for {courseTitle} was approved. Waiting for the new tutor to accept the assignment.",
                    $"tutor-replacement-{id}-approved-student",
                    id);

                await NotifyStudentParentsAsync(
                    entity.StudentId,
                    "Child's replacement request approved",
                    $"The tutor replacement request for {courseTitle} was approved and is waiting for the new tutor's acceptance.",
                    $"tutor-replacement-{id}-approved",
                    id);

                await NotifyUserAsync(
                    await GetTutorUserIdAsync(entity.CurrentTutorId),
                    "Student transfer approved",
                    $"A replacement for one of your {courseTitle} students was approved. The transfer completes once the new tutor accepts.",
                    $"tutor-replacement-{id}-approved-oldtutor",
                    id);

                return Ok(new
                {
                    message = "Request approved. The replacement tutor has been sent the assignment request.",
                    status = entity.Status,
                    assigned_tutor_id = entity.AssignedTutorId,
                    total_classes = entity.TotalClasses,
                    completed_classes = entity.CompletedClasses,
                    remaining_classes = entity.RemainingClasses,
                    fee_difference = entity.FeeDifference,
                    financial_status = entity.FinancialStatus
                });
            }

            return BadRequest(new
            {
                message = "Decision must be 'Under Review', 'Approved' or 'Rejected'."
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to review the request.", error = ex.Message });
        }
    }

    // ========================================================================
    // 9. REPLACEMENT TUTOR: ASSIGNMENT REQUESTS
    // GET /api/TutorReplacement/tutor/assignments
    // ========================================================================

    [Authorize(Roles = "Tutor")]
    [HttpGet("tutor/assignments")]
    public async Task<IActionResult> TutorGetAssignments()
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            var tutor = await GetCurrentTutorAsync(userId);
            if (tutor == null)
                return Unauthorized(new { message = "Tutor account not found." });

            var rows = await db.TutorReplacementRequests.AsNoTracking()
                .Where(r => r.AssignedTutorId == tutor.TutorId)
                .OrderByDescending(r => r.RequestDate)
                .ToListAsync();

            var pendingList = await ProjectRequestsAsync(
                rows.Where(r => r.Status == "Tutor Assignment Pending").ToList());
            var historyList = await ProjectRequestsAsync(
                rows.Where(r => r.Status != "Tutor Assignment Pending").ToList());

            return Ok(new
            {
                pending_assignments = pendingList,
                assignment_history = historyList,
                // legacy keys kept so older builds keep working
                pending = pendingList,
                history = historyList
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to load assignment requests.", error = ex.Message });
        }
    }

    // ========================================================================
    // 10. REPLACEMENT TUTOR: ACCEPT / REJECT ASSIGNMENT
    // PUT /api/TutorReplacement/tutor/respond/{id}
    //
    // On ACCEPT the remaining-class transfer runs inside ONE database
    // transaction (business rule 15): future classes move to the new tutor,
    // completed classes and all history stay untouched with the previous
    // tutor, the course plan's assigned tutor is updated and the financial
    // adjustment is recorded (but NEVER charged automatically - rule 6).
    // ========================================================================

    [Authorize(Roles = "Tutor")]
    [HttpPut("tutor/respond/{id:int}")]
    public async Task<IActionResult> TutorRespondToAssignment(
        int id, [FromBody] TutorAssignmentResponseDto dto)
    {
        // The WHOLE endpoint is guarded: nothing here can return an
        // unhandled exception (a hanging request caused app timeouts).
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            if (dto == null)
                return BadRequest(new { message = "Invalid request data." });

            var tutor = await GetCurrentTutorAsync(userId);
            if (tutor == null)
                return Unauthorized(new { message = "Tutor account not found." });

            var entity = await db.TutorReplacementRequests
                .FirstOrDefaultAsync(r => r.ReplacementRequestId == id);

            if (entity == null)
                return NotFound(new { message = "Assignment request not found." });

            if (entity.AssignedTutorId != tutor.TutorId)
                return Forbid();

            if (entity.Status != "Tutor Assignment Pending")
                return BadRequest(new { message = "This assignment request is no longer pending." });

            string courseTitle = await db.Courses
                .Where(c => c.CourseId == entity.CourseId)
                .Select(c => c.CourseTitle ?? "the course")
                .FirstOrDefaultAsync() ?? "the course";

            int? studentUserId = await GetStudentUserIdAsync(entity.StudentId);

            // ---------------- REJECT ----------------
            if (!dto.accept)
            {
                entity.TutorResponse = "Rejected";
                entity.TutorResponseAt = DateTime.UtcNow;
                entity.TutorRejectReason = string.IsNullOrWhiteSpace(dto.reason)
                    ? null
                    : dto.reason.Trim();
                entity.AssignedTutorId = null;   // student must select another tutor
                entity.PreferredTutorId = null;

                await db.SaveChangesAsync();

                string msg = $"The selected replacement tutor rejected the assignment for {courseTitle}. Please select another suitable tutor.";

                await NotifyUserAsync(studentUserId,
                    "Replacement tutor rejected the assignment", msg,
                    $"tutor-replacement-{id}-tutorrejected-student-{DateTime.UtcNow.Ticks}", id);

                await NotifyStudentParentsAsync(entity.StudentId,
                    "Replacement tutor rejected the assignment", msg,
                    $"tutor-replacement-{id}-tutorrejected-{DateTime.UtcNow.Ticks}", id);

                await NotifyAdminsAsync(
                    "Replacement tutor rejected the assignment",
                    $"The assigned tutor rejected replacement request #{id} for {courseTitle}. The student can now select another tutor.",
                    $"tutor-replacement-{id}-tutorrejected-{DateTime.UtcNow.Ticks}", id);

                return Ok(new
                {
                    message = "Assignment rejected. The student has been notified to select another tutor.",
                    status = entity.Status
                });
            }

            // The subject must still be admin-verified when the tutor accepts.
            var check = await ValidateReplacementTutorAsync(
                tutor.TutorId, entity.CourseId, entity.CurrentTutorId);

            if (!check.ok)
                return BadRequest(new { message = check.error });

            // ---------------- ACCEPT -> TRANSFER TRANSACTION ----------------
            // ONE database transaction (business rule 15). Everything is
            // re-loaded fresh INSIDE the transaction so no stale tracked
            // state from earlier queries can break the save.
            using var transaction = await db.Database.BeginTransactionAsync();

            try
            {
                db.ChangeTracker.Clear();

                var txEntity = await db.TutorReplacementRequests
                    .FirstOrDefaultAsync(r => r.ReplacementRequestId == id);

                if (txEntity == null ||
                    txEntity.Status != "Tutor Assignment Pending" ||
                    txEntity.AssignedTutorId != tutor.TutorId)
                {
                    await SafeRollbackAsync(transaction);
                    return BadRequest(new { message = "This assignment request is no longer pending." });
                }

                var classes = await LoadAssignmentClassesAsync(
                    txEntity.StudentId, txEntity.CourseId, txEntity.CurrentTutorId,
                    txEntity.RequestGroupId);

                int totalClasses = classes.totalPlanned;
                int completedClasses = classes.completed.Count;
                int remainingClasses = Math.Max(0, totalClasses - completedClasses);
                int transferred = 0;

                // Transfer ONLY the future classes (Accepted/Pending, today
                // or later). Completed classes and every historical row keep
                // the previous tutor (rules 9/10/11).
                var processedClassIds = new HashSet<int>();

                var movedStudent = await db.Students.AsNoTracking()
                    .FirstOrDefaultAsync(s => s.StudentId == txEntity.StudentId);
                decimal newMultiplier = BookingFees.ForLocation(tutor, movedStudent);

                foreach (var cls in classes.future)
                {
                    // Never process the same class row twice in one transfer.
                    if (!processedClassIds.Add(cls.RequestId)) continue;

                    // Already belongs to the new tutor - nothing to move.
                    if (cls.TutorId == tutor.TutorId) continue;

                    bool alreadyTransferred = await db.TutorReplacementClassTransfers
                        .AnyAsync(ct => ct.ClassRequestId == cls.RequestId);

                    if (alreadyTransferred) continue;   // rule 13 (also DB-unique)

                    db.TutorReplacementClassTransfers.Add(new TutorReplacementClassTransfer
                    {
                        ReplacementRequestId = txEntity.ReplacementRequestId,
                        ClassRequestId = cls.RequestId,
                        FromTutorId = txEntity.CurrentTutorId,
                        ToTutorId = tutor.TutorId,
                        TransferredAt = DateTime.UtcNow
                    });

                    cls.TutorId = tutor.TutorId;
                    cls.FeeMultiplier = newMultiplier;
                    transferred++;
                }

                // Keep the existing course plan consistent: the plan's
                // approved tutor becomes the replacement tutor (history is
                // preserved in the replacement tables + transfer rows).
                if (txEntity.RequestGroupId.HasValue)
                {
                    var plan = await db.RequestCoursePlans
                        .FirstOrDefaultAsync(p =>
                            p.RequestGroupId == txEntity.RequestGroupId.Value &&
                            p.ApprovedByTutorId == txEntity.CurrentTutorId);

                    if (plan != null)
                    {
                        plan.ApprovedByTutorId = tutor.TutorId;
                    }
                }

                // Financial adjustment snapshot (section 6) - recorded only.
                decimal? previousRate = txEntity.PreviousHourlyRate ??
                    await db.TutorCourseRates.AsNoTracking()
                        .Where(r => r.TutorId == txEntity.CurrentTutorId && r.CourseId == txEntity.CourseId)
                        .Select(r => (decimal?)r.HourlyRate)
                        .FirstOrDefaultAsync();

                decimal? newRate = await db.TutorCourseRates.AsNoTracking()
                    .Where(r => r.TutorId == tutor.TutorId && r.CourseId == txEntity.CourseId)
                    .Select(r => (decimal?)r.HourlyRate)
                    .FirstOrDefaultAsync();

                decimal? feeDifference = (previousRate.HasValue && newRate.HasValue)
                    ? (newRate.Value - previousRate.Value) * remainingClasses
                    : (decimal?)null;

                txEntity.TutorResponse = "Accepted";
                txEntity.TutorResponseAt = DateTime.UtcNow;
                txEntity.TutorRejectReason = null;
                txEntity.Status = "Completed";
                txEntity.TransferDate = DateTime.UtcNow;

                txEntity.TotalClasses = totalClasses;
                txEntity.CompletedClasses = completedClasses;
                txEntity.RemainingClasses = remainingClasses;
                txEntity.TransferredClasses = transferred;

                txEntity.PreviousHourlyRate = previousRate;
                txEntity.NewHourlyRate = newRate;
                txEntity.FeeDifference = feeDifference;
                txEntity.FinancialStatus = (feeDifference.HasValue && feeDifference.Value != 0)
                    ? "Pending Approval"
                    : "None";

                await db.SaveChangesAsync();
                await transaction.CommitAsync();

                // NOTIFICATIONS after successful commit (section 10).
                string studentMsg =
                    $"Your new tutor assignment for {courseTitle} is confirmed. " +
                    $"{transferred} remaining class(es) were transferred to the new tutor and the new tutor's schedule is now active.";

                await NotifyUserAsync(studentUserId,
                    "New tutor assignment confirmed", studentMsg,
                    $"tutor-replacement-{id}-completed-student", id);

                await NotifyStudentParentsAsync(txEntity.StudentId,
                    "New tutor assigned", studentMsg,
                    $"tutor-replacement-{id}-completed", id);

                await NotifyUserAsync(
                    await GetTutorUserIdAsync(txEntity.CurrentTutorId),
                    "Student assignment transferred",
                    $"One of your {courseTitle} students has been transferred to another tutor. Completed classes and history remain in your records; future classes were reassigned.",
                    $"tutor-replacement-{id}-completed-oldtutor", id);

                await NotifyUserAsync(
                    tutor.UserId,
                    "Student successfully assigned",
                    $"The {courseTitle} student has been assigned to you with {transferred} remaining class(es).",
                    $"tutor-replacement-{id}-completed-newtutor", id);

                if (txEntity.FinancialStatus == "Pending Approval")
                {
                    await NotifyAdminsAsync(
                        "Financial adjustment awaiting review",
                        $"Replacement request #{id} has a fee difference of {txEntity.FeeDifference:0.##} awaiting your review.",
                        $"tutor-replacement-{id}-financial-pending", id);
                }

                return Ok(new
                {
                    message = "Assignment accepted. Remaining classes were transferred to you.",
                    status = txEntity.Status,
                    total_classes = txEntity.TotalClasses,
                    completed_classes = txEntity.CompletedClasses,
                    remaining_classes = txEntity.RemainingClasses,
                    transferred_classes = txEntity.TransferredClasses,
                    fee_difference = txEntity.FeeDifference,
                    financial_status = txEntity.FinancialStatus
                });
            }
            catch (Exception ex)
            {
                // NEVER let a rollback failure hide the real error and hang
                // the request (this caused the app's 408 timeouts).
                await SafeRollbackAsync(transaction);

                string detail = FullExceptionText(ex);
                Console.WriteLine($"[TutorReplacement] Transfer failed for request #{id}: {detail}");

                return StatusCode(500, new
                {
                    message = "The transfer could not be completed. No changes were saved.",
                    error = ex.Message,
                    detail
                });
            }
        }
        catch (Exception ex)
        {
            string detail = FullExceptionText(ex);
            Console.WriteLine($"[TutorReplacement] Respond failed for request #{id}: {detail}");

            return StatusCode(500, new
            {
                message = "Unable to process the assignment response.",
                error = ex.Message,
                detail
            });
        }
    }

    /// <summary>
    /// Rolls a transaction back without ever throwing: SQL Server may have
    /// already completed it (e.g. after an aborted save), and calling
    /// RollbackAsync on a completed transaction throws
    /// InvalidOperationException("This SqlTransaction has completed...").
    /// </summary>
    private static async Task SafeRollbackAsync(Microsoft.EntityFrameworkCore.Storage.IDbContextTransaction transaction)
    {
        try
        {
            await transaction.RollbackAsync();
        }
        catch
        {
            // already completed / rolled back - nothing to do
        }
    }

    /// <summary>
    /// Full exception chain (including every inner exception) so the REAL
    /// database error is visible in the API response and the server log.
    /// </summary>
    private static string FullExceptionText(Exception ex)
    {
        var parts = new List<string>();
        Exception? current = ex;
        int guard = 0;

        while (current != null && guard++ < 8)
        {
            parts.Add($"{current.GetType().Name}: {current.Message}");
            current = current.InnerException;
        }

        return string.Join(" --> ", parts);
    }

    // ========================================================================

    // GET /api/TutorReplacement/tutor/replacement-info
    // ========================================================================

    [Authorize(Roles = "Tutor")]
    [HttpGet("tutor/replacement-info")]
    public async Task<IActionResult> TutorGetReplacementInfo()
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            var tutor = await GetCurrentTutorAsync(userId);
            if (tutor == null)
                return Unauthorized(new { message = "Tutor account not found." });

            // Requests where this tutor is being / was replaced (section 7:
            // previous tutor sees reason, status, transfer details, history).
            var asPrevious = await db.TutorReplacementRequests.AsNoTracking()
                .Where(r => r.CurrentTutorId == tutor.TutorId)
                .OrderByDescending(r => r.RequestDate)
                .ToListAsync();

            var asReplacement = await db.TutorReplacementRequests.AsNoTracking()
                .Where(r => r.AssignedTutorId == tutor.TutorId &&
                            r.Status == "Completed")
                .OrderByDescending(r => r.TransferDate)
                .ToListAsync();

            return Ok(new
            {
                as_previous_tutor = await ProjectRequestsAsync(asPrevious),
                as_replacement_tutor = await ProjectRequestsAsync(asReplacement)
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to load replacement information.", error = ex.Message });
        }
    }

    // ========================================================================
    // 12. ADMIN: FINANCIAL ADJUSTMENT REVIEW
    // PUT /api/TutorReplacement/admin/financial/{id}
    //
    // The adjustment is applied ONLY after Admin approval, and only through
    // the EXISTING fee record (Student_Course_Fee). Existing Payment rows
    // are never touched (rules 6 + 14).
    // ========================================================================

    [Authorize(Roles = "Admin")]
    [HttpPut("admin/financial/{id:int}")]
    public async Task<IActionResult> AdminReviewFinancialAdjustment(
        int id, [FromBody] FinancialReviewDto dto)
    {
        try
        {
            if (!TryGetUserId(out int adminUserId))
                return Unauthorized(new { message = "Invalid token." });

            if (dto == null)
                return BadRequest(new { message = "Invalid request data." });

            var entity = await db.TutorReplacementRequests
                .FirstOrDefaultAsync(r => r.ReplacementRequestId == id);

            if (entity == null)
                return NotFound(new { message = "Replacement request not found." });

            if (entity.FinancialStatus != "Pending Approval")
                return BadRequest(new { message = "No financial adjustment is awaiting review for this request." });

            entity.FinancialReviewedBy = adminUserId;
            entity.FinancialReviewedAt = DateTime.UtcNow;
            entity.FinancialRemarks = string.IsNullOrWhiteSpace(dto.remarks)
                ? null
                : dto.remarks.Trim();

            if (!dto.approve)
            {
                entity.FinancialStatus = "Rejected";
                await db.SaveChangesAsync();

                await NotifyUserAsync(
                    await GetStudentUserIdAsync(entity.StudentId),
                    "Fee adjustment decision",
                    "The transfer fee adjustment was reviewed and no additional charge or refund will be applied.",
                    $"tutor-replacement-{id}-financial-rejected", id);

                return Ok(new { message = "Financial adjustment rejected. No charges or refunds were applied.", financial_status = entity.FinancialStatus });
            }

            // APPLY through the existing fee record (never a new charge path).
            decimal difference = entity.FeeDifference ?? 0m;

            var fee = await db.StudentCourseFees
                .FirstOrDefaultAsync(f =>
                    f.StudentId == entity.StudentId &&
                    f.TutorId == entity.AssignedTutorId &&
                    f.CourseId == entity.CourseId);

            if (fee == null)
            {
                // No fee record exists yet for the new tutor - create it the
                // same way mark-course-done does, but ONLY for the difference.
                // fee_responsibility is NOT NULL in the DB, so it is set
                // explicitly from the student's existing preference.
                string feeResponsibility = await db.Students.AsNoTracking()
                    .Where(s => s.StudentId == entity.StudentId)
                    .Select(s => s.FeeResponsibility ?? "ByMe")
                    .FirstOrDefaultAsync() ?? "ByMe";

                fee = new StudentCourseFee
                {
                    StudentId = entity.StudentId,
                    TutorId = entity.AssignedTutorId!.Value,
                    CourseId = entity.CourseId,
                    TotalFee = Math.Max(0, difference),
                    CreatedDate = DateTime.Now,
                    FeeResponsibility = feeResponsibility
                };
                db.StudentCourseFees.Add(fee);
            }
            else
            {
                fee.TotalFee = Math.Max(0, fee.TotalFee + difference);
            }

            entity.FinancialStatus = "Approved";
            await db.SaveChangesAsync();

            string direction = difference > 0
                ? $"an additional amount of {difference:0.##}"
                : $"a refund adjustment of {Math.Abs(difference):0.##}";

            await NotifyUserAsync(
                await GetStudentUserIdAsync(entity.StudentId),
                "Fee adjustment applied",
                $"After Admin review, {direction} was applied to your course fee following the tutor transfer. Your payment history is unchanged.",
                $"tutor-replacement-{id}-financial-approved-student", id);

            await NotifyStudentParentsAsync(entity.StudentId,
                "Fee adjustment applied",
                $"A tutor transfer fee adjustment was reviewed and applied to your child's course fee.",
                $"tutor-replacement-{id}-financial-approved", id);

            return Ok(new
            {
                message = "Financial adjustment approved and applied through the existing fee record.",
                financial_status = entity.FinancialStatus,
                fee_difference = difference,
                new_total_fee = fee.TotalFee
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to review the financial adjustment.", error = ex.Message });
        }
    }

    // ========================================================================
    // 13. ADMIN: COMPLETE REPLACEMENT HISTORY FOR A STUDENT (section 11)
    // GET /api/TutorReplacement/admin/history/{studentId}
    // ========================================================================

    [Authorize(Roles = "Admin")]
    [HttpGet("admin/history/{studentId:int}")]
    public async Task<IActionResult> AdminGetStudentReplacementHistory(int studentId)
    {
        try
        {
            var rows = await db.TutorReplacementRequests.AsNoTracking()
                .Where(r => r.StudentId == studentId)
                .OrderByDescending(r => r.RequestDate)
                .ToListAsync();

            var projected = await ProjectRequestsAsync(rows);

            var requestIds = rows.Select(r => r.ReplacementRequestId).ToList();

            var transferRows = await db.TutorReplacementClassTransfers.AsNoTracking()
                .Where(ct => requestIds.Contains(ct.ReplacementRequestId))
                .OrderBy(ct => ct.TransferredAt)
                .Select(ct => new
                {
                    ct.ClassTransferId,
                    ct.ReplacementRequestId,
                    ct.ClassRequestId,
                    ct.FromTutorId,
                    ct.ToTutorId,
                    ct.TransferredAt
                })
                .ToListAsync();

            return Ok(new
            {
                student_id = studentId,
                total_requests = rows.Count,
                history = projected,
                class_transfers = transferRows
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to load the replacement history.", error = ex.Message });
        }
    }

    // ========================================================================
    // 14. PARENT: CHILD'S REPLACEMENT REQUESTS (section 9)
    // GET /api/TutorReplacement/parent/child/{studentId}
    //
    // Parents can ONLY access records of their own linked children.
    // ========================================================================

    [HttpGet("parent/child/{studentId:int}")]
    public async Task<IActionResult> ParentGetChildReplacements(int studentId)
    {
        try
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid token." });

            if (!User.IsInRole("Parent"))
                return Forbid();

            bool linked = await db.ParentStudents.AsNoTracking()
                .AnyAsync(p =>
                    p.ParentUserId == userId &&
                    p.StudentId == studentId &&
                    p.Status == "Active");

            if (!linked)
                return Forbid();   // parents only access linked children (rule 17)

            var rows = await db.TutorReplacementRequests.AsNoTracking()
                .Where(r => r.StudentId == studentId)
                .OrderByDescending(r => r.RequestDate)
                .ToListAsync();

            return Ok(new
            {
                student_id = studentId,
                total = rows.Count,
                requests = await ProjectRequestsAsync(rows)
            });
        }
        catch (Exception ex)
        {
            return StatusCode(500, new { message = "Unable to load your child's replacement requests.", error = ex.Message });
        }
    }

    // ========================================================================
    // DTOs
    // ========================================================================

    public sealed class CreateReplacementRequestDto
    {
        public int courseId { get; set; }
        public int currentTutorId { get; set; }
        public string? reason { get; set; }
        public string? description { get; set; }
        public int? preferredTutorId { get; set; }
    }

    public sealed class SelectReplacementTutorDto
    {
        public int tutorId { get; set; }
    }

    public sealed class AdminReviewReplacementDto
    {
        public string? decision { get; set; }       // Under Review | Approved | Rejected
        public string? adminRemarks { get; set; }   // required when rejecting
        public int? assignedTutorId { get; set; }   // optional alternative tutor
    }

    public sealed class TutorAssignmentResponseDto
    {
        public bool accept { get; set; }
        public string? reason { get; set; }
    }

    public sealed class FinancialReviewDto
    {
        public bool approve { get; set; }
        public string? remarks { get; set; }
    }
}
