using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

/// <summary>Optional question paper: the tutor attaches it to a draft, the assigned students download it.</summary>
[ApiController]
[Route("api/assessments/{id:int}/question-file")]
public sealed class AssessmentFileController : ControllerBase
{
    private readonly HouseofTutorContext db;
    private readonly SubmissionStorage storage;
    public AssessmentFileController(HouseofTutorContext db, SubmissionStorage storage)
    {
        this.db = db;
        this.storage = storage;
    }

    private async Task<Assessment?> Own(int id)
    {
        var tutor = await db.ActiveTutor(User.UserId());
        return tutor == null
            ? null
            : await db.Assessments.FirstOrDefaultAsync(a => a.AssessmentId == id && a.TutorId == tutor.TutorId);
    }

    [Authorize(Roles = "Tutor")]
    [HttpPost]
    [RequestSizeLimit(SubmissionStorage.MaxBytes + 1_000_000)]
    public async Task<IActionResult> Upload(int id, IFormFile? file)
    {
        var a = await Own(id);
        if (a == null) return NotFound(new { message = "Assessment not found." });
        if (a.Status != "Draft") return Conflict(new { message = "The question file can only be changed while this is a draft." });
        if (SubmissionStorage.Validate(file == null ? Array.Empty<IFormFile>() : new[] { file }) is string problem)
            return BadRequest(new { message = problem });

        var old = a.QuestionFileStored;
        var (stored, original, _) = await storage.Save(file!);
        a.QuestionFileStored = stored;
        a.QuestionFileName = original;
        try
        {
            await db.SaveChangesAsync();
        }
        catch
        {
            storage.Delete(stored);
            throw;
        }
        if (old != null) storage.Delete(old);
        return Ok(new { message = "Question file saved.", questionFileName = original });
    }

    [Authorize(Roles = "Tutor")]
    [HttpDelete]
    public async Task<IActionResult> Remove(int id)
    {
        var a = await Own(id);
        if (a == null) return NotFound(new { message = "Assessment not found." });
        if (a.Status != "Draft") return Conflict(new { message = "The question file can only be changed while this is a draft." });
        var old = a.QuestionFileStored;
        a.QuestionFileStored = a.QuestionFileName = null;
        await db.SaveChangesAsync();
        if (old != null) storage.Delete(old);
        return Ok(new { message = "Question file removed." });
    }

    [Authorize(Roles = "Tutor,Student")]
    [HttpGet]
    public async Task<IActionResult> Download(int id)
    {
        Assessment? a;
        if (User.IsInRole("Tutor"))
        {
            a = await Own(id);
        }
        else
        {
            var studentId = await db.StudentIdOf(User.UserId());
            a = await db.Assessments.AsNoTracking().FirstOrDefaultAsync(x =>
                x.AssessmentId == id && x.Status != "Draft" && x.Students.Any(s => s.StudentId == studentId));
        }
        var path = a?.QuestionFileStored == null ? null : storage.Find(a.QuestionFileStored);
        return path == null
            ? NotFound(new { message = "File not found." })
            : PhysicalFile(path, "application/octet-stream", a!.QuestionFileName);
    }
}
