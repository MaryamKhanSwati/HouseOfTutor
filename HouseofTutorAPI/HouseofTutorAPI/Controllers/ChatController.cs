using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using HouseofTutorAPI.Hubs;
using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

[ApiController]
[Route("api/[controller]")]
[Authorize(Roles = "Student,Tutor")]
public sealed class ChatController : ControllerBase
{
    // Keep this in sync with the eligible-history list used by ComplaintController.
    public static readonly string[] EligibleRequestStatuses =
        { "Accepted", "Complete", "Completed", "Cancelled", "Rescheduled", "Missed" };

    private readonly HouseofTutorContext _db;
    private readonly IHubContext<ChatHub> _hub;

    public ChatController(HouseofTutorContext db, IHubContext<ChatHub> hub)
    {
        _db = db;
        _hub = hub;
    }

    public static string GroupName(int studentUserId, int tutorUserId)
    {
        var lower = Math.Min(studentUserId, tutorUserId);
        var upper = Math.Max(studentUserId, tutorUserId);
        return $"chat-users-{lower}-{upper}";
    }

    /// <summary>Conversations for the signed-in student or tutor only.</summary>
    [HttpGet("conversations")]
    public async Task<IActionResult> GetConversations(CancellationToken ct)
    {
        var me = CurrentUserId();
        if (me == null) return Unauthorized();
        var user = await _db.Users.AsNoTracking().SingleOrDefaultAsync(u => u.UserId == me.Value, ct);
        if (user == null || user.Role is not ("Student" or "Tutor")) return Forbid();

        var relationshipRows = await _db.Requests.AsNoTracking()
            .Where(r => r.Student != null && r.Tutor != null &&
                        r.Student.UserId.HasValue && r.Tutor.UserId.HasValue &&
                        r.Status != null && EligibleRequestStatuses.Contains(r.Status) &&
                        (user.Role == "Student" ? r.Student.UserId == me.Value : r.Tutor.UserId == me.Value))
            .Select(r => new
            {
                OtherUserId = user.Role == "Student" ? r.Tutor!.UserId!.Value : r.Student!.UserId!.Value,
                StudentId = r.StudentId!.Value,
                TutorId = r.TutorId!.Value,
                StudentUserId = r.Student!.UserId!.Value,
                TutorUserId = r.Tutor!.UserId!.Value,
                RequestId = r.RequestId,
                CourseName = r.Course != null ? r.Course.CourseTitle : null
            })
            .ToListAsync(ct);

        var pairs = relationshipRows.GroupBy(x => x.OtherUserId).ToList();
        var otherIds = pairs.Select(g => g.Key).Distinct().ToList();
        var names = await _db.Users.AsNoTracking().Where(u => otherIds.Contains(u.UserId))
            .ToDictionaryAsync(u => u.UserId, u => u.FullName ?? (u.Role ?? "User"), ct);

        var result = new List<ConversationDto>();
        foreach (var pair in pairs)
        {
            var first = pair.First();
            var last = await _db.ChatMessages.AsNoTracking()
                .Where(m => m.StudentId == first.StudentId && m.TutorId == first.TutorId)
                .OrderByDescending(m => m.SentAt).ThenByDescending(m => m.MessageId)
                .Select(m => new { m.MessageText, m.SentAt })
                .FirstOrDefaultAsync(ct);
            var unread = await _db.ChatMessages.AsNoTracking().CountAsync(m =>
                m.StudentId == first.StudentId && m.TutorId == first.TutorId &&
                m.ReceiverUserId == me.Value && !m.IsRead, ct);
            var relatedRequests = pair.Select(x => x.RequestId).Distinct().ToArray();
            var subjects = pair.Select(x => x.CourseName).Where(x => !string.IsNullOrWhiteSpace(x))
                .Select(x => x!).Distinct().ToArray();
            result.Add(new ConversationDto(
                first.OtherUserId,
                names.GetValueOrDefault(first.OtherUserId, user.Role == "Student" ? "Tutor" : "Student"),
                user.Role == "Student" ? "Tutor" : "Student",
                last?.MessageText,
                last?.SentAt,
                unread,
                subjects,
                relatedRequests));
        }
        result = result.OrderByDescending(c => c.LastMessageAt ?? DateTime.MinValue).ToList();
        return Ok(new { conversations = result });
    }

    /// <summary>History in chronological order. Opening marks incoming messages read.</summary>
    [HttpGet("messages/{otherUserId:int}")]
    public async Task<IActionResult> GetMessages(int otherUserId, CancellationToken ct)
    {
        var me = CurrentUserId();
        if (me == null) return Unauthorized();
        var pair = await ResolvePair(me.Value, otherUserId, ct);
        if (pair == null) return Forbid();

        var unread = await _db.ChatMessages.Where(m =>
                m.StudentId == pair.StudentId && m.TutorId == pair.TutorId &&
                m.ReceiverUserId == me.Value && !m.IsRead)
            .ToListAsync(ct);
        var readAt = DateTime.UtcNow;
        foreach (var message in unread)
        {
            message.IsRead = true;
            message.ReadAt = readAt;
        }
        if (unread.Count > 0) await _db.SaveChangesAsync(ct);

        var items = await _db.ChatMessages.AsNoTracking()
            .Where(m => m.StudentId == pair.StudentId && m.TutorId == pair.TutorId)
            .OrderBy(m => m.SentAt).ThenBy(m => m.MessageId)
            .Select(m => new
            {
                m.MessageId,
                m.StudentId,
                m.TutorId,
                m.SenderUserId,
                m.ReceiverUserId,
                m.RelatedRequestId,
                m.MessageText,
                m.SentAt,
                m.IsRead,
                m.ReadAt,
                SenderName = _db.Users.Where(u => u.UserId == m.SenderUserId).Select(u => u.FullName).FirstOrDefault()
            })
            .ToListAsync(ct);

        // Read receipts are delivered to the conversation participant in real time.
        if (unread.Count > 0)
            await _hub.Clients.Group(GroupName(pair.StudentUserId, pair.TutorUserId))
                .SendAsync("MessagesRead", new { readerUserId = me.Value, readAt }, ct);

        return Ok(new { messages = items });
    }

    /// <summary>Persists a text message; receiver is always the other member of an eligible pair.</summary>
    [HttpPost("messages")]
    public async Task<IActionResult> SendMessage([FromBody] SendChatMessageRequest request, CancellationToken ct)
    {
        var me = CurrentUserId();
        if (me == null) return Unauthorized();
        if (request == null || request.OtherUserId <= 0 || string.IsNullOrWhiteSpace(request.MessageText))
            return BadRequest(new { message = "Recipient and message are required." });
        var text = request.MessageText.Trim();
        if (text.Length > 2000) return BadRequest(new { message = "Messages are limited to 2000 characters." });

        var pair = await ResolvePair(me.Value, request.OtherUserId, ct);
        if (pair == null) return Forbid();

        if (request.RelatedRequestId.HasValue)
        {
            var belongs = await _db.Requests.AsNoTracking().AnyAsync(r =>
                r.RequestId == request.RelatedRequestId.Value &&
                r.StudentId == pair.StudentId && r.TutorId == pair.TutorId &&
                r.Status != null && EligibleRequestStatuses.Contains(r.Status), ct);
            if (!belongs) return BadRequest(new { message = "Class/request is not part of this relationship." });
        }

        var message = new ChatMessage
        {
            StudentId = pair.StudentId,
            TutorId = pair.TutorId,
            SenderUserId = me.Value,
            ReceiverUserId = request.OtherUserId,
            RelatedRequestId = request.RelatedRequestId,
            MessageText = text,
            SentAt = DateTime.UtcNow,
            IsRead = false,
            ReadAt = null
        };
        _db.ChatMessages.Add(message);
        await _db.SaveChangesAsync(ct);

        var senderName = await _db.Users.AsNoTracking().Where(u => u.UserId == me.Value)
            .Select(u => u.FullName).FirstOrDefaultAsync(ct);
        var dto = new ChatMessageDto(message.MessageId, message.StudentId, message.TutorId,
            message.SenderUserId, message.ReceiverUserId, message.RelatedRequestId,
            message.MessageText, message.SentAt, message.IsRead, message.ReadAt, senderName ?? "User");
        await _hub.Clients.Group(GroupName(pair.StudentUserId, pair.TutorUserId))
            .SendAsync("NewMessage", dto, ct);
        return Ok(dto);
    }

    [HttpGet("unread-count")]
    public async Task<IActionResult> GetUnreadCount(CancellationToken ct)
    {
        var me = CurrentUserId();
        if (me == null) return Unauthorized();
        var count = await _db.ChatMessages.AsNoTracking()
            .CountAsync(m => m.ReceiverUserId == me.Value && !m.IsRead, ct);
        return Ok(new { count });
    }

    private int? CurrentUserId() =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    /// <summary>Accept only users with a qualifying Request; resolve both legacy profile IDs.</summary>
    private async Task<ResolvedPair?> ResolvePair(int currentUserId, int otherUserId, CancellationToken ct)
    {
        if (currentUserId == otherUserId) return null;
        var user = await _db.Users.AsNoTracking().SingleOrDefaultAsync(u => u.UserId == currentUserId, ct);
        if (user == null) return null;

        var row = await _db.Requests.AsNoTracking()
            .Where(r => r.Student != null && r.Tutor != null &&
                        r.Student.UserId.HasValue && r.Tutor.UserId.HasValue &&
                        r.Status != null && EligibleRequestStatuses.Contains(r.Status) &&
                        ((r.Student.UserId == currentUserId && r.Tutor.UserId == otherUserId) ||
                         (r.Student.UserId == otherUserId && r.Tutor.UserId == currentUserId)))
            .Select(r => new
            {
                StudentId = r.StudentId!.Value,
                TutorId = r.TutorId!.Value,
                StudentUserId = r.Student!.UserId!.Value,
                TutorUserId = r.Tutor!.UserId!.Value
            })
            .FirstOrDefaultAsync(ct);
        if (row == null) return null;
        // Do not rely only on a caller-supplied role claim. Ensure the current user
        // is on one of the two profiles and the recipient is the counterpart.
        if (user.Role == "Student" && (row.StudentUserId != currentUserId || row.TutorUserId != otherUserId)) return null;
        if (user.Role == "Tutor" && (row.TutorUserId != currentUserId || row.StudentUserId != otherUserId)) return null;
        if (user.Role is not ("Student" or "Tutor")) return null;
        return new ResolvedPair(row.StudentId, row.TutorId, row.StudentUserId, row.TutorUserId);
    }

    private sealed record ResolvedPair(int StudentId, int TutorId, int StudentUserId, int TutorUserId);
}

public sealed class SendChatMessageRequest
{
    [Range(1, int.MaxValue)] public int OtherUserId { get; set; }
    [Required, StringLength(2000)] public string MessageText { get; set; } = string.Empty;
    public int? RelatedRequestId { get; set; }
}

public sealed record ChatMessageDto(
    long MessageId, int StudentId, int TutorId, int SenderUserId, int ReceiverUserId,
    int? RelatedRequestId, string MessageText, DateTime SentAt, bool IsRead,
    DateTime? ReadAt, string SenderName);

public sealed record ConversationDto(
    int OtherUserId, string OtherName, string OtherRole, string? LastMessage,
    DateTime? LastMessageAt, int UnreadCount, string[] Subjects, int[] RequestIds);
