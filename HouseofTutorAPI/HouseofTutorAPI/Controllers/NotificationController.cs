using System.Security.Claims;
using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

[ApiController]
[Route("api/[controller]")]
[Authorize]
public sealed class NotificationController : ControllerBase
{
    private readonly HouseofTutorDbContext _db;
    public NotificationController(HouseofTutorDbContext db) => _db = db;

    private bool TryUserId(out int userId) => int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out userId);

    [HttpGet("my-notifications")]
    public async Task<ActionResult<NotificationListDto>> MyNotifications(CancellationToken ct)
    {
        if (!TryUserId(out var userId)) return Unauthorized(new { message = "Invalid token" });
        var rows = await _db.Notifications.AsNoTracking().Where(n => n.UserId == userId)
            .OrderByDescending(n => n.CreatedAt).ThenByDescending(n => n.NotificationId)
            .Select(n => new NotificationDto
            {
                NotificationId = n.NotificationId,
                NotificationType = n.NotificationType,
                Title = n.Title,
                Message = n.Message,
                RelatedRequestId = n.RelatedRequestId,
                RelatedPaymentId = n.RelatedPaymentId,
                RelatedClassId = n.RelatedClassId,
                IsRead = n.IsRead,
                CreatedAt = n.CreatedAt,
                ReadAt = n.ReadAt,
                ActionRoute = n.ActionRoute,
                ActionId = n.ActionId
            }).ToListAsync(ct);
        return Ok(new NotificationListDto { Notifications = rows, UnreadCount = rows.Count(n => !n.IsRead) });
    }

    [HttpGet("unread-count")]
    public async Task<ActionResult<UnreadCountDto>> UnreadCount(CancellationToken ct)
    {
        if (!TryUserId(out var userId)) return Unauthorized(new { message = "Invalid token" });
        return Ok(new UnreadCountDto { Count = await _db.Notifications.CountAsync(n => n.UserId == userId && !n.IsRead, ct) });
    }

    // Fetching an individual notification means it has been opened; only its owner can access it.
    [HttpGet("{notificationId:long}")]
    public async Task<ActionResult<NotificationDto>> Get(long notificationId, CancellationToken ct)
    {
        if (!TryUserId(out var userId)) return Unauthorized(new { message = "Invalid token" });
        var row = await _db.Notifications.FirstOrDefaultAsync(n => n.NotificationId == notificationId && n.UserId == userId, ct);
        if (row == null) return NotFound();
        if (!row.IsRead) { row.IsRead = true; row.ReadAt = DateTime.UtcNow; await _db.SaveChangesAsync(ct); }
        return Ok(ToDto(row));
    }

    [HttpPut("mark-read/{notificationId:long}")]
    public async Task<IActionResult> MarkRead(long notificationId, CancellationToken ct)
    {
        if (!TryUserId(out var userId)) return Unauthorized(new { message = "Invalid token" });
        var row = await _db.Notifications.FirstOrDefaultAsync(n => n.NotificationId == notificationId && n.UserId == userId, ct);
        if (row == null) return NotFound();
        if (!row.IsRead) { row.IsRead = true; row.ReadAt = DateTime.UtcNow; await _db.SaveChangesAsync(ct); }
        return NoContent();
    }

    [HttpPut("mark-all-read")]
    public async Task<IActionResult> MarkAllRead(CancellationToken ct)
    {
        if (!TryUserId(out var userId)) return Unauthorized(new { message = "Invalid token" });
        var now = DateTime.UtcNow;
        await _db.Notifications.Where(n => n.UserId == userId && !n.IsRead)
            .ExecuteUpdateAsync(setters => setters.SetProperty(n => n.IsRead, true).SetProperty(n => n.ReadAt, now), ct);
        return NoContent();
    }

    private static NotificationDto ToDto(Notification n) => new()
    {
        NotificationId = n.NotificationId,
        NotificationType = n.NotificationType,
        Title = n.Title,
        Message = n.Message,
        RelatedRequestId = n.RelatedRequestId,
        RelatedPaymentId = n.RelatedPaymentId,
        RelatedClassId = n.RelatedClassId,
        IsRead = n.IsRead,
        CreatedAt = n.CreatedAt,
        ReadAt = n.ReadAt,
        ActionRoute = n.ActionRoute,
        ActionId = n.ActionId
    };
}