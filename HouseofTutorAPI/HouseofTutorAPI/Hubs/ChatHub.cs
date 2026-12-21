using HouseofTutorAPI.Controllers;
using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using System.Security.Claims;

namespace HouseofTutorAPI.Hubs;

/// <summary>Authenticated SignalR room subscription. Message writes stay in ChatController.</summary>
[Authorize(Roles = "Student,Tutor")]
public sealed class ChatHub : Hub
{
    private readonly HouseofTutorContext _db;
    public ChatHub(HouseofTutorContext db) => _db = db;

    public async Task JoinConversation(int otherUserId)
    {
        var me = CurrentUserId();
        if (me == null || otherUserId == me) throw new HubException("Invalid conversation.");
        var ids = await PairForUsers(me.Value, otherUserId);
        if (ids == null) throw new HubException("No eligible student–tutor relationship exists.");
        var role = Context.User?.FindFirstValue(ClaimTypes.Role);
        if ((ids.Value.StudentUserId == me.Value && !string.Equals(role, "Student", StringComparison.OrdinalIgnoreCase)) ||
            (ids.Value.TutorUserId == me.Value && !string.Equals(role, "Tutor", StringComparison.OrdinalIgnoreCase)))
            throw new HubException("The signed-in role does not match this chat relationship.");
        await Groups.AddToGroupAsync(Context.ConnectionId, ChatController.GroupName(ids.Value.StudentUserId, ids.Value.TutorUserId));
    }

    public Task LeaveConversation(int otherUserId)
    {
        var me = CurrentUserId();
        if (me == null || otherUserId == me) return Task.CompletedTask;
        var lower = Math.Min(me.Value, otherUserId);
        var upper = Math.Max(me.Value, otherUserId);
        return Groups.RemoveFromGroupAsync(Context.ConnectionId, $"chat-users-{lower}-{upper}");
    }

    private int? CurrentUserId() => int.TryParse(Context.User?.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    // Return canonical student/tutor user ids only if a qualifying booking exists.
    private async Task<(int StudentUserId, int TutorUserId)?> PairForUsers(int me, int other)
    {
        var pair = await _db.Requests.AsNoTracking()
            .Where(r => r.Student != null && r.Tutor != null &&
                        r.Student.UserId.HasValue && r.Tutor.UserId.HasValue &&
                        ((r.Student.UserId.Value == me && r.Tutor.UserId.Value == other) ||
                         (r.Student.UserId.Value == other && r.Tutor.UserId.Value == me)) &&
                        r.Status != null && ChatController.EligibleRequestStatuses.Contains(r.Status))
            .Select(r => new { StudentUserId = r.Student!.UserId!.Value, TutorUserId = r.Tutor!.UserId!.Value })
            .FirstOrDefaultAsync();
        return pair == null ? null : (pair.StudentUserId, pair.TutorUserId);
    }
}
