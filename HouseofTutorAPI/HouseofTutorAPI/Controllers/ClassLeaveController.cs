using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

/// <summary>A student asks for leave from one upcoming one-to-one class; the tutor approves or rejects it.</summary>
[ApiController]
[Route("api")]
public sealed class ClassLeaveController : ControllerBase
{
    private readonly HouseofTutorContext db;
    private readonly NotificationService notifications;
    private readonly ILogger<ClassLeaveController> logger;
    public ClassLeaveController(HouseofTutorContext db, NotificationService notifications,
        ILogger<ClassLeaveController> logger)
    {
        this.db = db;
        this.notifications = notifications;
        this.logger = logger;
    }

    private static bool Started(Request r) =>
        r.ClassDate == null || r.ClassDate < PakistanTime.Today()
        || (r.ClassDate == PakistanTime.Today()
            && (!Scheduling.TryRange(r.Time, out var start, out _) || start <= TimeOnly.FromDateTime(PakistanTime.Now())));

    [Authorize(Roles = "Student")]
    [HttpGet("Student/leave-requests")]
    public async Task<IActionResult> Mine()
    {
        var studentId = await db.StudentIdOf(User.UserId());
        return Ok(await db.Requests.AsNoTracking()
            .Where(r => r.StudentId == studentId && r.LeaveStatus != null)
            .Select(r => new { r.RequestId, r.LeaveStatus, r.LeaveReason }).ToListAsync());
    }

    [Authorize(Roles = "Student")]
    [HttpPost("Student/request-leave")]
    public async Task<IActionResult> Ask([FromBody] LeaveDto dto)
    {
        var reason = (dto.Reason ?? "").Trim();
        if (reason.Length is < 5 or > 200)
            return BadRequest(new { message = "Write a reason of 5 to 200 characters." });

        var studentId = await db.StudentIdOf(User.UserId());
        var cls = await db.Requests.FirstOrDefaultAsync(r => r.RequestId == dto.RequestId && r.StudentId == studentId);
        if (cls == null) return NotFound(new { message = "Class not found." });
        if (cls.Status != "Accepted" || Started(cls))
            return BadRequest(new { message = "You can only ask for leave from an upcoming accepted class." });
        if (!await db.OneToOneClasses().AnyAsync(r => r.RequestId == cls.RequestId))
            return BadRequest(new { message = "Leave is only for one-to-one classes, not study group classes." });
        if (cls.LeaveStatus != null)
            return Conflict(new { message = $"You already asked for leave from this class ({cls.LeaveStatus.ToLower()})." });

        cls.LeaveStatus = "Pending";
        cls.LeaveReason = reason;
        await db.SaveChangesAsync();

        var name = (await db.StudentNames(new[] { studentId!.Value })).GetValueOrDefault(studentId.Value, "A student");
        await Tell(await db.Tutors.Where(t => t.TutorId == cls.TutorId).Select(t => t.UserId).FirstOrDefaultAsync(),
            "LeaveRequested", "Class leave request",
            $"{name} asked for leave from the class on {cls.ClassDate:dd MMM yyyy} ({cls.Time}). Reason: {reason}",
            cls.RequestId, "TutorLeaveRequests");
        return Ok(new { message = "Leave request sent to your tutor." });
    }

    [Authorize(Roles = "Tutor")]
    [HttpGet("Tutor/leave-requests")]
    public async Task<IActionResult> ForTutor()
    {
        var tutor = await db.ActiveTutor(User.UserId());
        if (tutor == null) return NotFound(new { message = "Tutor not found." });
        var rows = await (
            from r in db.Requests.AsNoTracking()
            join s in db.Students on r.StudentId equals s.StudentId
            join u in db.Users on s.UserId equals u.UserId
            join c in db.Courses on r.CourseId equals c.CourseId
            where r.TutorId == tutor.TutorId && r.LeaveStatus != null
            orderby r.LeaveStatus == "Pending" ? 0 : 1, r.ClassDate descending
            select new { Class = r, StudentName = u.FullName, c.CourseTitle }).Take(200).ToListAsync();
        return Ok(rows.Select(x => new
        {
            x.Class.RequestId,
            x.StudentName,
            x.CourseTitle,
            x.Class.ClassDate,
            x.Class.Time,
            x.Class.LeaveStatus,
            x.Class.LeaveReason,
            canDecide = x.Class.LeaveStatus == "Pending" && x.Class.Status == "Accepted" && !Started(x.Class)
        }));
    }

    [Authorize(Roles = "Tutor")]
    [HttpPut("Tutor/decide-leave/{id:int}")]
    public async Task<IActionResult> Decide(int id, [FromBody] LeaveDecisionDto dto)
    {
        var tutor = await db.ActiveTutor(User.UserId());
        var cls = tutor == null
            ? null
            : await db.Requests.FirstOrDefaultAsync(r => r.RequestId == id && r.TutorId == tutor.TutorId);
        if (cls?.LeaveStatus == null) return NotFound(new { message = "Leave request not found." });
        if (cls.LeaveStatus != "Pending")
            return Conflict(new { message = $"This leave was already {cls.LeaveStatus.ToLower()}." });
        if (cls.Status != "Accepted" || Started(cls))
            return BadRequest(new { message = "This class is no longer upcoming." });

        cls.LeaveStatus = dto.Approve ? "Approved" : "Rejected";
        await db.SaveChangesAsync();

        await Tell(await db.Students.Where(s => s.StudentId == cls.StudentId).Select(s => s.UserId).FirstOrDefaultAsync(),
            dto.Approve ? "LeaveApproved" : "LeaveRejected", $"Leave {cls.LeaveStatus.ToLower()}",
            $"Your leave for the class on {cls.ClassDate:dd MMM yyyy} ({cls.Time}) was {cls.LeaveStatus.ToLower()}.",
            cls.RequestId, "StudentAllClasses");
        return Ok(new { message = $"Leave {cls.LeaveStatus.ToLower()}." });
    }

    private async Task Tell(int? userId, string type, string title, string message, int requestId, string route)
    {
        if (userId == null) return;
        try
        {
            await notifications.CreateAsync(userId.Value, type, title, message,
                $"leave:{type}:{requestId}:{userId}", classId: requestId, actionRoute: route, actionId: requestId);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "The leave change was saved but its notification was not.");
        }
    }
}

public sealed record LeaveDto(int RequestId, string? Reason);
public sealed record LeaveDecisionDto(bool Approve);
