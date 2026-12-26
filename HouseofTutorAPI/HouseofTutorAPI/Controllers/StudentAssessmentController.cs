using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

/// <summary>The student's assigned work. Marks and feedback appear only after publication.</summary>
[ApiController]
[Route("api/student/assessments")]
[Authorize(Roles = "Student")]
public sealed class StudentAssessmentController : ControllerBase
{
    private readonly HouseofTutorContext db;
    private readonly SubmissionStorage storage;
    private readonly AcademicNotifications notify;

    public StudentAssessmentController(HouseofTutorContext db, SubmissionStorage storage,
        AcademicNotifications notify)
    {
        this.db = db;
        this.storage = storage;
        this.notify = notify;
    }

    private async Task<List<object>> Load(int studentId, int? assessmentId)
    {
        var rows = await db.AssessmentStudents.AsNoTracking()
            .Include(s => s.Assessment).ThenInclude(a => a.Topics)
            .Include(s => s.Files)
            .Where(s => s.StudentId == studentId && s.Assessment.Status != "Draft"
                        && (assessmentId == null || s.AssessmentId == assessmentId))
            .OrderByDescending(s => s.Assessment.AssessmentDate).ThenByDescending(s => s.AssessmentId)
            .ToListAsync();
        var courses = await db.CourseTitles(rows.Select(r => r.Assessment.CourseId));
        var tutors = await db.TutorNames(rows.Select(r => r.Assessment.TutorId));
        var topicNames = await db.TopicNames(rows.SelectMany(r => r.Assessment.Topics.Select(t => t.TopicId)));
        var now = PakistanTime.Now();

        return rows.Select(r =>
        {
            var a = r.Assessment;
            var published = r.ResultPublishedAt != null;
            var assignment = a.AssessmentType == "Assignment";
            var block = assignment
                ? AcademicCalculator.SubmissionBlock(a.Status, a.SubmissionDeadline ?? now, now, r.SubmittedAt,
                    r.ReviewedAt, r.ResultPublishedAt, r.ResubmissionUntil)
                : null;
            return (object)new
            {
                a.AssessmentId,
                a.Title,
                a.AssessmentType,
                a.Description,
                a.Instructions,
                a.QuestionFileName,
                courseTitle = courses.GetValueOrDefault(a.CourseId, "Untitled course"),
                tutorName = tutors.GetValueOrDefault(a.TutorId, "Tutor"),
                topics = a.Topics.Select(t => topicNames.GetValueOrDefault(t.TopicId, "Topic")),
                a.AssessmentDate,
                a.SubmissionDeadline,
                a.TotalMarks,
                a.PassingMarks,
                a.Status,
                isRetake = a.RetakeOfAssessmentId != null,
                published,
                marks = published ? r.ObtainedMarks : null,
                isAbsent = published && r.IsAbsent,
                percentage = published && r.ObtainedMarks != null
                    ? AcademicCalculator.Percentage(r.ObtainedMarks.Value, a.TotalMarks) : (decimal?)null,
                result = !published ? null : r.IsAbsent ? "Absent"
                    : r.ObtainedMarks >= a.PassingMarks ? "Passed" : "Failed",
                feedback = published ? r.Feedback : null,
                submissionStatus = assignment
                    ? AcademicCalculator.AssignmentStatus(r.SubmittedAt, r.IsLate, r.ReviewedAt, r.ResultPublishedAt)
                    : null,
                r.SubmittedAt,
                r.ResubmissionUntil,
                canSubmit = assignment && block == null,
                submitBlockedReason = block,
                files = r.Files.Where(f => f.IsCurrent)
                    .Select(f => new { f.FileId, f.OriginalName, f.SizeBytes, f.UploadedAt })
            };
        }).ToList();
    }

    [HttpGet]
    public async Task<IActionResult> List()
    {
        var studentId = await db.StudentIdOf(User.UserId());
        if (studentId == null) return NotFound(new { message = "Student not found." });
        return Ok(await Load(studentId.Value, null));
    }

    [HttpGet("{id:int}")]
    public async Task<IActionResult> Detail(int id)
    {
        var studentId = await db.StudentIdOf(User.UserId());
        if (studentId == null) return NotFound(new { message = "Student not found." });
        var item = (await Load(studentId.Value, id)).FirstOrDefault();
        return item == null ? NotFound(new { message = "Assessment not found." }) : Ok(item);
    }

    /// <summary>Uploads and submits in one step. Earlier files are kept, marked as replaced.</summary>
    [HttpPost("{id:int}/submit")]
    [RequestSizeLimit(SubmissionStorage.MaxFiles * SubmissionStorage.MaxBytes + 1_000_000)]
    public async Task<IActionResult> Submit(int id, [FromForm] List<IFormFile> files)
    {
        var studentId = await db.StudentIdOf(User.UserId());
        if (studentId == null) return NotFound(new { message = "Student not found." });
        var row = await db.AssessmentStudents.Include(s => s.Assessment).Include(s => s.Files)
            .FirstOrDefaultAsync(s => s.AssessmentId == id && s.StudentId == studentId
                                      && s.Assessment.Status != "Draft");
        if (row == null || row.Assessment.AssessmentType != "Assignment")
            return NotFound(new { message = "Assignment not found." });

        var now = PakistanTime.Now();
        var deadline = row.Assessment.SubmissionDeadline ?? now;
        var block = AcademicCalculator.SubmissionBlock(row.Assessment.Status, deadline, now, row.SubmittedAt,
            row.ReviewedAt, row.ResultPublishedAt, row.ResubmissionUntil);
        if (block != null) return Conflict(new { message = block });
        var error = SubmissionStorage.Validate(files);
        if (error != null) return BadRequest(new { message = error });

        var saved = new List<string>();
        try
        {
            foreach (var old in row.Files) old.IsCurrent = false;
            foreach (var file in files)
            {
                var (stored, original, type) = await storage.Save(file);
                saved.Add(stored);
                row.Files.Add(new AssessmentSubmissionFile
                {
                    StoredName = stored,
                    OriginalName = original,
                    ContentType = type,
                    SizeBytes = file.Length,
                    UploadedAt = DateTime.UtcNow,
                    IsCurrent = true
                });
            }
            row.SubmittedAt = now;
            row.IsLate = now > deadline;
            row.ResubmissionUntil = null;
            row.ReviewedAt = null;
            await db.SaveChangesAsync();
        }
        catch (Exception ex)
        {
            saved.ForEach(storage.Delete);
            if (ex is DbUpdateConcurrencyException)
                return Conflict(new { message = "This assignment changed at the same time. Reload and try again." });
            throw;
        }
        await notify.Submitted(row.Assessment, row);
        return Ok(new { message = row.IsLate ? "Submitted late." : "Submitted." });
    }
}
