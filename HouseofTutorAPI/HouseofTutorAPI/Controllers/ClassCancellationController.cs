using System.Security.Claims;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

[ApiController]
[Authorize]
[Route("api/[controller]")]
public sealed class ClassCancellationController : ControllerBase
{
    private readonly HouseofTutorContext _db;
    private readonly IConfiguration _configuration;
    private readonly NotificationService _notifications;
    private readonly ILogger<ClassCancellationController> _logger;

    public ClassCancellationController(
        HouseofTutorContext db,
        IConfiguration configuration,
        NotificationService notifications,
        ILogger<ClassCancellationController> logger)
    {
        _db = db;
        _configuration = configuration;
        _notifications = notifications;
        _logger = logger;
    }

    // GET /api/ClassCancellation/quote/{requestId}
    [HttpGet("quote/{requestId:int}")]
    public async Task<IActionResult> GetQuote(int requestId, CancellationToken ct)
    {
        var student = await GetStudentAsync(ct);
        if (student == null) return Forbid();

        var booking = await _db.Requests.AsNoTracking()
            .SingleOrDefaultAsync(r => r.RequestId == requestId && r.StudentId == student.StudentId, ct);
        if (booking == null) return NotFound(new { message = "Class booking not found." });
        if (!string.Equals(booking.Status, "Accepted", StringComparison.OrdinalIgnoreCase))
            return Conflict(new { message = "Only an accepted class can be cancelled." });

        var pending = await _db.Set<ClassCancellationRequest>().AnyAsync(
            c => c.RequestId == requestId && c.Status == "Pending", ct);
        if (pending) return Conflict(new { message = "A cancellation request is already pending for this class." });

        if (!TryGetClassStart(booking, out var classStartsAt))
            return BadRequest(new { message = "The class date/time is incomplete; please contact support." });
        if (classStartsAt <= GetPakistanTime())
            return Conflict(new { message = "A class that has already started cannot be cancelled." });

        var allowedHours = Math.Max(0, _configuration.GetValue("CancellationPolicy:AllowedHours", 24));
        var lateFee = Math.Max(0m, _configuration.GetValue("CancellationPolicy:LateFee", 500m));
        var late = classStartsAt - GetPakistanTime() < TimeSpan.FromHours(allowedHours);

        return Ok(new CancellationQuoteDto(requestId, classStartsAt, allowedHours,
            late ? lateFee : 0m, late, _configuration["CancellationPolicy:Currency"] ?? "PKR"));
    }

    // POST /api/ClassCancellation/request/{requestId}
    [HttpPost("request/{requestId:int}")]
    public async Task<IActionResult> CreateRequest(int requestId, [FromBody] CreateCancellationRequestDto dto, CancellationToken ct)
    {
        if (!ModelState.IsValid) return ValidationProblem(ModelState);
        if (string.IsNullOrWhiteSpace(dto.Reason) || dto.Reason.Trim().Length < 3)
            return BadRequest(new { message = "Please provide a cancellation reason (at least 3 characters)." });
        var student = await GetStudentAsync(ct);
        if (student == null) return Forbid();

        var booking = await _db.Requests.SingleOrDefaultAsync(
            r => r.RequestId == requestId && r.StudentId == student.StudentId, ct);
        if (booking == null) return NotFound(new { message = "Class booking not found." });
        if (!string.Equals(booking.Status, "Accepted", StringComparison.OrdinalIgnoreCase))
            return Conflict(new { message = "Only an accepted class can be cancelled." });
        if (booking.TutorId == null) return Conflict(new { message = "This class has no assigned tutor." });

        if (!TryGetClassStart(booking, out var classStartsAt))
            return BadRequest(new { message = "The class date/time is incomplete; please contact support." });
        var now = GetPakistanTime();
        if (classStartsAt <= now) return Conflict(new { message = "A class that has already started cannot be cancelled." });

        var dbSet = _db.Set<ClassCancellationRequest>();
        if (await dbSet.AnyAsync(c => c.RequestId == requestId && c.Status == "Pending", ct))
            return Conflict(new { message = "A cancellation request is already pending for this class." });

        var allowedHours = Math.Max(0, _configuration.GetValue("CancellationPolicy:AllowedHours", 24));
        var configuredFee = Math.Max(0m, _configuration.GetValue("CancellationPolicy:LateFee", 500m));
        var late = classStartsAt - now < TimeSpan.FromHours(allowedHours);
        var cancellation = new ClassCancellationRequest
        {
            RequestId = requestId,
            Reason = dto.Reason.Trim(),
            Status = "Pending",
            CancellationFee = late ? configuredFee : 0m,
            IsLate = late,
            RequestedAt = DateTime.UtcNow
        };
        dbSet.Add(cancellation);
        try
        {
            await _db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException)
        {
            // The filtered unique index in the migration protects parallel submissions.
            return Conflict(new { message = "A cancellation request is already pending for this class." });
        }

        var tutorUserId = await _db.Tutors.Where(t => t.TutorId == booking.TutorId)
            .Select(t => t.UserId).SingleOrDefaultAsync(ct);
        await TryNotifyAsync(tutorUserId, "ClassCancellationRequested",
            "Class cancellation request", "A student requested to cancel a booked class.",
            $"class-cancel:requested:{cancellation.CancellationId}:{tutorUserId}", requestId,
            "TutorCancellationRequests", cancellation.CancellationId, ct);

        return Ok(new
        {
            message = "Cancellation request sent to your tutor.",
            cancellationId = cancellation.CancellationId,
            status = cancellation.Status,
            cancellationFee = cancellation.CancellationFee,
            isLate = cancellation.IsLate,
            currency = _configuration["CancellationPolicy:Currency"] ?? "PKR"
        });
    }

    // GET /api/ClassCancellation/student
    [HttpGet("student")]
    public async Task<IActionResult> GetStudentRequests(CancellationToken ct)
    {
        var student = await GetStudentAsync(ct);
        if (student == null) return Forbid();
        var rows = await BuildListQuery()
            .Where(x => x.StudentId == student.StudentId)
            .OrderByDescending(x => x.RequestedAt)
            .ToListAsync(ct);
        return Ok(rows);
    }

    // GET /api/ClassCancellation/tutor
    [HttpGet("tutor")]
    public async Task<IActionResult> GetTutorRequests(CancellationToken ct)
    {
        var tutor = await GetTutorAsync(ct);
        if (tutor == null) return Forbid();
        var rows = await BuildListQuery()
            .Where(x => x.TutorId == tutor.TutorId)
            .OrderByDescending(x => x.RequestedAt)
            .ToListAsync(ct);
        return Ok(rows);
    }

    // PUT /api/ClassCancellation/{cancellationId}/decision
    [HttpPut("{cancellationId:int}/decision")]
    public async Task<IActionResult> Decide(int cancellationId, [FromBody] DecideCancellationRequestDto dto, CancellationToken ct)
    {
        if (!ModelState.IsValid) return ValidationProblem(ModelState);
        var decision = dto.Decision.Trim();
        if (!decision.Equals("Approved", StringComparison.OrdinalIgnoreCase) &&
            !decision.Equals("Rejected", StringComparison.OrdinalIgnoreCase))
            return BadRequest(new { message = "Decision must be Approved or Rejected." });

        var tutor = await GetTutorAsync(ct);
        if (tutor == null) return Forbid();
        var cancellation = await _db.Set<ClassCancellationRequest>()
            .SingleOrDefaultAsync(c => c.CancellationId == cancellationId, ct);
        if (cancellation == null) return NotFound(new { message = "Cancellation request not found." });
        if (cancellation.Status != "Pending") return Conflict(new { message = "This request has already been decided." });

        var booking = await _db.Requests.SingleOrDefaultAsync(
            r => r.RequestId == cancellation.RequestId && r.TutorId == tutor.TutorId, ct);
        if (booking == null) return NotFound(new { message = "Class booking not found." });
        if (!string.Equals(booking.Status, "Accepted", StringComparison.OrdinalIgnoreCase))
            return Conflict(new { message = "This booking is no longer active." });

        var approved = decision.Equals("Approved", StringComparison.OrdinalIgnoreCase);
        cancellation.Status = approved ? "Approved" : "Rejected";
        cancellation.TutorResponse = string.IsNullOrWhiteSpace(dto.Response) ? null : dto.Response.Trim();
        cancellation.DecidedAt = DateTime.UtcNow;
        // Preserve all existing booking behavior: only approved cancellation changes the class status.
        if (approved) booking.Status = "Cancelled";
        await _db.SaveChangesAsync(ct);

        var studentUserId = await _db.Students.Where(s => s.StudentId == booking.StudentId)
            .Select(s => s.UserId).SingleOrDefaultAsync(ct);
        var feeText = cancellation.CancellationFee == 0m
            ? "No cancellation fee applies."
            : $"The late cancellation fee is {_configuration["CancellationPolicy:Currency"] ?? "PKR"} {cancellation.CancellationFee:0.00}.";
        await TryNotifyAsync(studentUserId,
            approved ? "ClassCancellationApproved" : "ClassCancellationRejected",
            approved ? "Cancellation approved" : "Cancellation rejected",
            approved ? $"Your tutor approved the class cancellation. {feeText}" : "Your tutor rejected the class cancellation request.",
            $"class-cancel:{cancellation.Status.ToLowerInvariant()}:{cancellation.CancellationId}:{studentUserId}",
            booking.RequestId, "StudentCancellationRequests", cancellation.CancellationId, ct);

        return Ok(new { message = approved ? "Cancellation approved; class marked cancelled." : "Cancellation rejected; class remains scheduled.", status = cancellation.Status });
    }

    private IQueryable<CancellationListItem> BuildListQuery() =>
        from c in _db.Set<ClassCancellationRequest>().AsNoTracking()
        join r in _db.Requests.AsNoTracking() on c.RequestId equals r.RequestId
        join s in _db.Students.AsNoTracking() on r.StudentId!.Value equals s.StudentId
        join su in _db.Users.AsNoTracking() on s.UserId!.Value equals su.UserId
        join t in _db.Tutors.AsNoTracking() on r.TutorId!.Value equals t.TutorId
        join tu in _db.Users.AsNoTracking() on t.UserId!.Value equals tu.UserId
        join course in _db.Courses.AsNoTracking() on r.CourseId!.Value equals course.CourseId into courseJoin
        from course in courseJoin.DefaultIfEmpty()
        select new CancellationListItem
        {
            CancellationId = c.CancellationId,
            RequestId = r.RequestId,
            StudentId = s.StudentId,
            TutorId = t.TutorId,
            StudentName = su.FullName ?? "Student",
            TutorName = tu.FullName ?? "Tutor",
            CourseName = course == null ? "Class" : course.CourseTitle ?? "Class",
            ClassDate = r.ClassDate,
            Day = r.Day,
            Time = r.Time,
            ClassStatus = r.Status,
            Reason = c.Reason,
            Status = c.Status,
            CancellationFee = c.CancellationFee,
            Currency = _configuration["CancellationPolicy:Currency"] ?? "PKR",
            IsLate = c.IsLate,
            RequestedAt = c.RequestedAt,
            DecidedAt = c.DecidedAt,
            TutorResponse = c.TutorResponse
        };

    private async Task<Student?> GetStudentAsync(CancellationToken ct)
    {
        var id = GetUserId();
        return id == null ? null : await _db.Students.AsNoTracking().SingleOrDefaultAsync(s => s.UserId == id, ct);
    }

    private async Task<Tutor?> GetTutorAsync(CancellationToken ct)
    {
        var id = GetUserId();
        return id == null ? null : await _db.Tutors.AsNoTracking().SingleOrDefaultAsync(t => t.UserId == id, ct);
    }

    private int? GetUserId()
    {
        var value = User.FindFirst(ClaimTypes.NameIdentifier)?.Value ?? User.FindFirst("sub")?.Value;
        return int.TryParse(value, out var id) ? id : null;
    }

    private static bool TryGetClassStart(Request request, out DateTime startsAt) =>
        ClassTimeHelper.TryGetClassStart(request.ClassDate, request.Time, request.Day, GetPakistanTime(), out startsAt);

    private static DateTime GetPakistanTime()
    {
        TimeZoneInfo zone;
        try { zone = TimeZoneInfo.FindSystemTimeZoneById("Pakistan Standard Time"); }
        catch (TimeZoneNotFoundException) { zone = TimeZoneInfo.FindSystemTimeZoneById("Asia/Karachi"); }
        return TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, zone);
    }

    private async Task TryNotifyAsync(int? userId, string type, string title, string message,
        string dedupeKey, int requestId, string route, int actionId, CancellationToken ct)
    {
        if (userId is not int id) return;
        try
        {
            await _notifications.CreateAsync(id, type, title, message, dedupeKey,
                requestId: requestId, classId: requestId, actionRoute: route, actionId: actionId, ct: ct);
        }
        catch (Exception ex) { _logger.LogError(ex, "Unable to create cancellation notification for request {RequestId}.", requestId); }
    }

    private sealed class CancellationListItem
    {
        public int CancellationId { get; init; }
        public int RequestId { get; init; }
        public int StudentId { get; init; }
        public int TutorId { get; init; }
        public string StudentName { get; init; } = "";
        public string TutorName { get; init; } = "";
        public string CourseName { get; init; } = "";
        public DateOnly? ClassDate { get; init; }
        public string? Day { get; init; }
        public string? Time { get; init; }
        public string? ClassStatus { get; init; }
        public string Reason { get; init; } = "";
        public string Status { get; init; } = "";
        public decimal CancellationFee { get; init; }
        public string Currency { get; init; } = "PKR";
        public bool IsLate { get; init; }
        public DateTime RequestedAt { get; init; }
        public DateTime? DecidedAt { get; init; }
        public string? TutorResponse { get; init; }
    }
}
