using System.Security.Claims;
using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

[ApiController]
[Route("api/[controller]")]
public sealed class AccountRestoreController : ControllerBase
{
    private readonly HouseofTutorDbContext _db;

    public AccountRestoreController(HouseofTutorDbContext db)
    {
        _db = db;
    }

    // A signed-in Blocked Student/Tutor submits a request for their own account.
    [Authorize]
    [HttpPost("me")]
    public async Task<IActionResult> SubmitMyRestoreRequest(
        [FromBody] CreateRestoreRequestDto dto,
        CancellationToken cancellationToken)
    {
        var userId = GetCurrentUserId();
        if (userId is null)
            return Unauthorized(new { message = "User ID is missing from the token." });

        var user = await _db.Users
            .FirstOrDefaultAsync(u => u.UserId == userId.Value, cancellationToken);

        if (user is null)
            return Unauthorized(new { message = "User account was not found." });

        if (!IsStudentOrTutor(user.Role))
            return Forbid();

        if (!string.Equals(user.AccountStatus, "Blocked", StringComparison.OrdinalIgnoreCase))
        {
            return Conflict(new
            {
                message = "Only a blocked account can request restoration.",
                accountStatus = user.AccountStatus
            });
        }

        var alreadyPending = await _db.AccountRestoreRequests.AnyAsync(
            r => r.UserId == userId.Value && r.RequestStatus == "Pending",
            cancellationToken);

        if (alreadyPending)
            return Conflict(new { message = "You already have a pending restoration request." });

        var request = new AccountRestoreRequest
        {
            UserId = userId.Value,
            RequestMessage = string.IsNullOrWhiteSpace(dto?.RequestMessage)
                ? null
                : dto.RequestMessage.Trim(),
            RequestStatus = "Pending",
            RequestedAt = DateTime.UtcNow
        };

        _db.AccountRestoreRequests.Add(request);

        try
        {
            await _db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            // The filtered unique index is the final protection against two
            // simultaneous requests from the same user.
            return Conflict(new { message = "A pending restoration request already exists." });
        }

        return CreatedAtAction(
            nameof(GetMyRestoreRequest),
            new { },
            new
            {
                restoreRequestId = request.RestoreRequestId,
                requestStatus = request.RequestStatus,
                requestedAt = request.RequestedAt,
                message = "Restoration request submitted."
            });
    }

    // Lets a blocked user see their latest request; the middleware below
    // should allow this route and the POST route above, and no other app routes.
    [Authorize]
    [HttpGet("me")]
    public async Task<IActionResult> GetMyRestoreRequest(CancellationToken cancellationToken)
    {
        var userId = GetCurrentUserId();
        if (userId is null)
            return Unauthorized(new { message = "User ID is missing from the token." });

        var accountStatus = await _db.Users.AsNoTracking()
            .Where(u => u.UserId == userId.Value)
            .Select(u => u.AccountStatus)
            .FirstOrDefaultAsync(cancellationToken);

        if (accountStatus is null)
            return Unauthorized(new { message = "User account was not found." });

        var request = await _db.AccountRestoreRequests
            .AsNoTracking()
            .Where(r => r.UserId == userId.Value)
            .OrderByDescending(r => r.RequestedAt)
            .Select(r => new
            {
                r.RestoreRequestId,
                r.RequestStatus,
                r.RequestMessage,
                r.RequestedAt,
                r.ReviewedAt,
                r.AdminRemarks
            })
            .FirstOrDefaultAsync(cancellationToken);

        return Ok(new { accountStatus, request });
    }

    [Authorize(Roles = "Admin")]
    [HttpGet("admin/pending")]
    public async Task<IActionResult> GetPendingRequests(CancellationToken cancellationToken)
    {
        var requests = await _db.AccountRestoreRequests
            .AsNoTracking()
            .Where(r => r.RequestStatus == "Pending")
            .OrderBy(r => r.RequestedAt)
            .Select(r => new
            {
                r.RestoreRequestId,
                r.UserId,
                fullName = r.User.FullName,
                email = r.User.Email,
                role = r.User.Role,
                accountStatus = r.User.AccountStatus,
                r.RequestMessage,
                r.RequestedAt
            })
            .ToListAsync(cancellationToken);

        return Ok(requests);
    }

    [Authorize(Roles = "Admin")]
    [HttpPut("admin/{requestId:int}/decision")]
    public async Task<IActionResult> ReviewRestoreRequest(
        int requestId,
        [FromBody] ReviewRestoreRequestDto dto,
        CancellationToken cancellationToken)
    {
        var adminUserId = GetCurrentUserId();
        if (adminUserId is null)
            return Unauthorized(new { message = "Admin user ID is missing from the token." });

        var request = await _db.AccountRestoreRequests
            .Include(r => r.User)
            .FirstOrDefaultAsync(r => r.RestoreRequestId == requestId, cancellationToken);

        if (request is null)
            return NotFound(new { message = "Restoration request not found." });

        if (request.RequestStatus != "Pending")
            return Conflict(new { message = "This request has already been reviewed." });

        if (!string.Equals(request.User.AccountStatus, "Blocked", StringComparison.OrdinalIgnoreCase))
            return Conflict(new { message = "The account is no longer blocked; this request cannot be reviewed." });

        var approve = dto?.Approve == true;
        request.RequestStatus = approve ? "Approved" : "Rejected";
        request.ReviewedByUserId = adminUserId.Value;
        request.ReviewedAt = DateTime.UtcNow;
        request.AdminRemarks = string.IsNullOrWhiteSpace(dto?.AdminRemarks)
            ? null
            : dto.AdminRemarks.Trim();

        // Rejecting a restoration request leaves the account Blocked.
        // Only approval changes the account back to Active.
        if (approve)
        {
            request.User.AccountStatus = "Active";
            request.User.AccountStatusChangedAt = DateTime.UtcNow;

            if (string.Equals(request.User.Role, "Tutor", StringComparison.OrdinalIgnoreCase))
            {
                var tutor = await _db.Tutors.FirstOrDefaultAsync(
                    t => t.UserId == request.UserId, cancellationToken);
                if (tutor != null) tutor.Status = "Approved";
            }
            else if (string.Equals(request.User.Role, "Student", StringComparison.OrdinalIgnoreCase))
            {
                var student = await _db.Students.FirstOrDefaultAsync(
                    s => s.UserId == request.UserId, cancellationToken);
                if (student != null) student.Status = "Active";
            }
        }

        await _db.SaveChangesAsync(cancellationToken);

        return Ok(new
        {
            message = approve
                ? "Restoration approved; the account is Active."
                : "Restoration rejected; the account remains Blocked.",
            restoreRequestId = request.RestoreRequestId,
            requestStatus = request.RequestStatus,
            accountStatus = request.User.AccountStatus
        });
    }

    // Admin account action endpoint. Use this from AdminController's existing
    // block/reject actions, or call it from the admin UI instead.
    [Authorize(Roles = "Admin")]
    [HttpPut("admin/users/{userId:int}/status")]
    public async Task<IActionResult> SetAccountStatus(
        int userId,
        [FromBody] SetAccountStatusDto dto,
        CancellationToken cancellationToken)
    {
        var status = dto?.AccountStatus?.Trim();
        var allowedStatuses = new[] { "Pending", "Active", "Blocked", "Rejected" };

        if (status is null || !allowedStatuses.Contains(status, StringComparer.OrdinalIgnoreCase))
        {
            return BadRequest(new
            {
                message = "accountStatus must be Pending, Active, Blocked, or Rejected."
            });
        }

        var user = await _db.Users
            .FirstOrDefaultAsync(u => u.UserId == userId, cancellationToken);

        if (user is null)
            return NotFound(new { message = "User not found." });

        if (!IsStudentOrTutor(user.Role))
            return BadRequest(new { message = "Only Student and Tutor accounts can be changed here." });

        var normalizedStatus = allowedStatuses.First(
            s => s.Equals(status, StringComparison.OrdinalIgnoreCase));

        user.AccountStatus = normalizedStatus;
        user.AccountStatusChangedAt = DateTime.UtcNow;

        if (string.Equals(user.Role, "Tutor", StringComparison.OrdinalIgnoreCase))
        {
            var tutor = await _db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId, cancellationToken);
            if (tutor != null)
                tutor.Status = normalizedStatus == "Active" ? "Approved" : normalizedStatus;
        }
        else
        {
            var student = await _db.Students.FirstOrDefaultAsync(s => s.UserId == userId, cancellationToken);
            if (student != null)
                student.Status = normalizedStatus;
        }

        await _db.SaveChangesAsync(cancellationToken);

        return Ok(new
        {
            userId = user.UserId,
            role = user.Role,
            accountStatus = user.AccountStatus,
            accountStatusChangedAt = user.AccountStatusChangedAt
        });
    }

    private int? GetCurrentUserId()
    {
        var value = User.FindFirstValue(ClaimTypes.NameIdentifier);
        return int.TryParse(value, out var id) ? id : null;
    }

    private static bool IsStudentOrTutor(string? role) =>
        string.Equals(role, "Student", StringComparison.OrdinalIgnoreCase) ||
        string.Equals(role, "Tutor", StringComparison.OrdinalIgnoreCase);
}

public sealed class CreateRestoreRequestDto
{
    public string? RequestMessage { get; set; }
}

public sealed class ReviewRestoreRequestDto
{
    public bool Approve { get; set; }
    public string? AdminRemarks { get; set; }
}

public sealed class SetAccountStatusDto
{
    public string? AccountStatus { get; set; }
}