using System.Security.Claims;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

/// <summary>The admin posts notices; everyone else reads the ones meant for their role.</summary>
[Authorize]
[ApiController]
[Route("api/[controller]")]
public sealed class AnnouncementController : ControllerBase
{
    private static readonly string[] Audiences = { "All", "Student", "Tutor", "Parent" };
    private readonly HouseofTutorContext db;
    public AnnouncementController(HouseofTutorContext db) => this.db = db;

    private static string? Problem(AnnouncementDto dto)
    {
        if ((dto.Title ?? "").Trim().Length is 0 or > 100) return "Enter a title of at most 100 characters.";
        if ((dto.Message ?? "").Trim().Length is 0 or > 1000) return "Enter a message of at most 1000 characters.";
        return Audiences.Contains(dto.Audience) ? null : "Choose who should see it.";
    }

    private static void Apply(Announcement row, AnnouncementDto dto)
    {
        row.Title = dto.Title!.Trim();
        row.Message = dto.Message!.Trim();
        row.Audience = dto.Audience!;
    }

    [HttpGet]
    public async Task<IActionResult> List()
    {
        var role = User.FindFirstValue(ClaimTypes.Role);
        return Ok(await db.Announcements.AsNoTracking()
            .Where(a => role == "Admin" || a.Audience == "All" || a.Audience == role)
            .OrderByDescending(a => a.CreatedDate).ThenByDescending(a => a.AnnouncementId)
            .ToListAsync());
    }

    [Authorize(Roles = "Admin")]
    [HttpPost]
    public async Task<IActionResult> Create([FromBody] AnnouncementDto dto)
    {
        if (Problem(dto) is string problem) return BadRequest(new { message = problem });
        var row = new Announcement { CreatedDate = PakistanTime.Now() };
        Apply(row, dto);
        db.Announcements.Add(row);
        await db.SaveChangesAsync();
        return Ok(new { message = "Announcement posted.", row.AnnouncementId });
    }

    [Authorize(Roles = "Admin")]
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, [FromBody] AnnouncementDto dto)
    {
        if (Problem(dto) is string problem) return BadRequest(new { message = problem });
        var row = await db.Announcements.FindAsync(id);
        if (row == null) return NotFound(new { message = "Announcement not found." });
        Apply(row, dto);
        await db.SaveChangesAsync();
        return Ok(new { message = "Announcement updated." });
    }

    [Authorize(Roles = "Admin")]
    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        var row = await db.Announcements.FindAsync(id);
        if (row == null) return NotFound(new { message = "Announcement not found." });
        db.Announcements.Remove(row);
        await db.SaveChangesAsync();
        return Ok(new { message = "Announcement deleted." });
    }
}

public sealed record AnnouncementDto(string? Title, string? Message, string? Audience);
