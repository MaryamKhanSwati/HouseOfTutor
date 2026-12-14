using System.Security.Claims;
using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>
/// Re-reads account status from SQL for every authenticated request so an old
/// JWT cannot continue to use normal APIs after an Admin blocks/rejects it.
/// A Blocked account may use only GET/POST /api/AccountRestore/me.
/// </summary>
public sealed class AccountStatusMiddleware
{
    private readonly RequestDelegate _next;

    public AccountStatusMiddleware(RequestDelegate next)
    {
        _next = next;
    }

    public async Task InvokeAsync(HttpContext context, HouseofTutorDbContext db)
    {
        // A previous blocked/rejected token must not prevent a user from
        // logging in again or create a new account on this device.
        if (IsAnonymousAuthEndpoint(context.Request.Method, context.Request.Path))
        {
            await _next(context);
            return;
        }

        var principal = context.User;
        var idText = principal.FindFirstValue(ClaimTypes.NameIdentifier);

        // Anonymous endpoints (including login/register) are handled normally.
        if (principal.Identity?.IsAuthenticated != true ||
            !int.TryParse(idText, out var userId))
        {
            await _next(context);
            return;
        }

        var accountStatus = await db.Users
            .AsNoTracking()
            .Where(u => u.UserId == userId)
            .Select(u => u.AccountStatus)
            .SingleOrDefaultAsync(context.RequestAborted);

        if (accountStatus is null)
        {
            context.Response.StatusCode = StatusCodes.Status401Unauthorized;
            await context.Response.WriteAsJsonAsync(
                new { message = "Account was not found." }, context.RequestAborted);
            return;
        }

        if (string.Equals(accountStatus, "Active", StringComparison.OrdinalIgnoreCase))
        {
            await _next(context);
            return;
        }

        if (string.Equals(accountStatus, "Blocked", StringComparison.OrdinalIgnoreCase) &&
            IsRestoreSelfService(context.Request.Method, context.Request.Path))
        {
            await _next(context);
            return;
        }

        context.Response.StatusCode = StatusCodes.Status403Forbidden;
        await context.Response.WriteAsJsonAsync(
            new
            {
                message = accountStatus.Equals("Blocked", StringComparison.OrdinalIgnoreCase)
                    ? "This account is blocked. You may only view or submit a restoration request."
                    : "This account is not permitted to access the application.",
                accountStatus
            },
            context.RequestAborted);
    }

    private static bool IsAnonymousAuthEndpoint(string method, PathString path) =>
        HttpMethods.IsPost(method) &&
        (string.Equals(path.Value, "/api/Auth/login", StringComparison.OrdinalIgnoreCase) ||
         string.Equals(path.Value, "/api/Auth/register", StringComparison.OrdinalIgnoreCase));

    private static bool IsRestoreSelfService(string method, PathString path)
    {
        return string.Equals(path.Value, "/api/AccountRestore/me", StringComparison.OrdinalIgnoreCase) &&
               (HttpMethods.IsGet(method) || HttpMethods.IsPost(method));
    }
}