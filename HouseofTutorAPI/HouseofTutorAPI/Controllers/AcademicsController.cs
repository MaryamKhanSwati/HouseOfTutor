using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

/// <summary>
/// Read-only performance reports and private file download. Ownership is checked here on every
/// request: a student sees only themselves, a parent only linked children, a tutor only their
/// own students and their own assessments.
/// </summary>
[ApiController]
[Route("api/academics")]
[Authorize]
public sealed class AcademicsController : ControllerBase
{
    private readonly HouseofTutorContext db;
    private readonly AcademicReportBuilder reports;
    private readonly SubmissionStorage storage;

    public AcademicsController(HouseofTutorContext db, AcademicReportBuilder reports, SubmissionStorage storage)
    {
        this.db = db;
        this.reports = reports;
        this.storage = storage;
    }

    private ObjectResult Denied(string message) => StatusCode(403, new { message });

    private async Task<IActionResult> Respond(int studentId, int? tutorId, bool pdf)
    {
        var report = await reports.Build(studentId, tutorId);
        if (report == null) return NotFound(new { message = "Student not found." });
        return pdf
            ? File(AcademicReportBuilder.Pdf(report), "application/pdf", $"progress-report-{studentId}.pdf")
            : Ok(report);
    }

    private async Task<IActionResult> Mine(bool pdf)
    {
        var studentId = await db.StudentIdOf(User.UserId());
        return studentId == null ? NotFound(new { message = "Student not found." })
            : await Respond(studentId.Value, null, pdf);
    }

    [Authorize(Roles = "Student"), HttpGet("me")]
    public Task<IActionResult> Me() => Mine(false);

    [Authorize(Roles = "Student"), HttpGet("me/pdf")]
    public Task<IActionResult> MyPdf() => Mine(true);

    private async Task<IActionResult> Child(int studentId, bool pdf) =>
        (await db.ChildIds(User.UserId() ?? 0)).Contains(studentId)
            ? await Respond(studentId, null, pdf)
            : Denied("This student does not belong to you.");

    [Authorize(Roles = "Parent"), HttpGet("parent/children/{studentId:int}")]
    public Task<IActionResult> ParentChild(int studentId) => Child(studentId, false);

    [Authorize(Roles = "Parent"), HttpGet("parent/children/{studentId:int}/pdf")]
    public Task<IActionResult> ParentChildPdf(int studentId) => Child(studentId, true);

    private async Task<IActionResult> TutorReport(int studentId, bool pdf)
    {
        var tutor = await db.ActiveTutor(User.UserId());
        if (tutor == null || !(await db.Teaching(tutor.TutorId)).Any(x => x.StudentId == studentId))
            return Denied("This student is not enrolled with you.");
        return await Respond(studentId, tutor.TutorId, pdf);
    }

    [Authorize(Roles = "Tutor"), HttpGet("tutor/students/{studentId:int}")]
    public Task<IActionResult> TutorStudent(int studentId) => TutorReport(studentId, false);

    [Authorize(Roles = "Tutor"), HttpGet("tutor/students/{studentId:int}/pdf")]
    public Task<IActionResult> TutorStudentPdf(int studentId) => TutorReport(studentId, true);

    /// <summary>Progress of the tutor's students and topic-wise results of the tutor's assessments.</summary>
    [Authorize(Roles = "Tutor"), HttpGet("tutor/overview")]
    public async Task<IActionResult> TutorOverview(int? courseId = null)
    {
        var tutor = await db.ActiveTutor(User.UserId());
        if (tutor == null) return Denied("Only an approved tutor can view this.");
        var settings = await db.Settings();
        var teaching = (await db.Teaching(tutor.TutorId))
            .Where(x => courseId == null || x.CourseId == courseId).ToList();
        var studentIds = teaching.Select(x => x.StudentId).Distinct().ToList();
        var effective = AcademicCalculator.Effective(
            await db.Results(studentIds, tutor.TutorId, courseId), settings.RetakePolicy);
        var names = await db.StudentNames(studentIds);
        var courses = await db.CourseTitles(teaching.Select(x => x.CourseId));
        var marked = effective.Where(r => r.Percentage != null).ToList();

        var topicIds = marked.SelectMany(r => r.TopicIds).Distinct().ToList();
        var topicNames = await db.TopicNames(topicIds);
        var covered = (await db.GroupClassTopics.AsNoTracking()
            .Where(t => topicIds.Contains(t.TopicId) && t.GroupClass.TutorId == tutor.TutorId
                        && t.GroupClass.Status == "Completed")
            .Select(t => t.TopicId).Distinct().ToListAsync()).ToHashSet();

        return Ok(new
        {
            courses = teaching.Select(x => x.CourseId).Distinct()
                .Select(id => new { courseId = id, courseTitle = courses.GetValueOrDefault(id, "Untitled course") })
                .OrderBy(c => c.courseTitle),
            students = studentIds.Select(id =>
            {
                var mine = effective.Where(r => r.StudentId == id).ToList();
                var trend = AcademicCalculator.OverallTrend(mine, settings.TrendMargin);
                var average = AcademicCalculator.Average(
                    mine.Where(r => r.Percentage != null).Select(r => r.Percentage!.Value));
                return new
                {
                    studentId = id,
                    name = names.GetValueOrDefault(id, "Student"),
                    average,
                    assessments = mine.Count,
                    trend = trend.Status,
                    change = trend.Change,
                    isWeak = average < settings.WeakThreshold
                };
            }).OrderBy(s => s.name),
            topics = marked.SelectMany(r => r.TopicIds.Select(t => (TopicId: t, Result: r)))
                .GroupBy(x => x.TopicId).Select(g =>
                {
                    var average = AcademicCalculator.Average(g.Select(x => x.Result.Percentage!.Value))!.Value;
                    var weakStudents = g.GroupBy(x => x.Result.StudentId)
                        .Count(s => s.Average(x => x.Result.Percentage!.Value) < settings.WeakThreshold);
                    return new
                    {
                        topicId = g.Key,
                        topicName = topicNames.GetValueOrDefault(g.Key, "Topic"),
                        courseTitle = courses.GetValueOrDefault(g.First().Result.CourseId, "Untitled course"),
                        average,
                        status = AcademicCalculator.TopicStatus(average, settings.WeakThreshold, settings.StrongThreshold),
                        assessments = g.Select(x => x.Result.AssessmentId).Distinct().Count(),
                        weakStudents,
                        completed = covered.Contains(g.Key),
                        needsRevision = average < settings.WeakThreshold || weakStudents > 0
                    };
                }).OrderBy(t => t.average)
        });
    }

    /// <summary>A submitted file: the student who uploaded it or the tutor who set the work.</summary>
    [Authorize(Roles = "Student,Tutor"), HttpGet("files/{fileId:int}")]
    public async Task<IActionResult> Download(int fileId)
    {
        var file = await db.AssessmentSubmissionFiles.AsNoTracking()
            .Include(f => f.AssessmentStudent).ThenInclude(s => s.Assessment)
            .FirstOrDefaultAsync(f => f.FileId == fileId);
        if (file == null) return NotFound(new { message = "File not found." });

        bool allowed;
        if (User.IsInRole("Student"))
            allowed = await db.StudentIdOf(User.UserId()) == file.AssessmentStudent.StudentId;
        else
            allowed = (await db.ActiveTutor(User.UserId()))?.TutorId == file.AssessmentStudent.Assessment.TutorId;
        // The same answer as a missing file, so ids cannot be probed.
        var path = allowed ? storage.Find(file.StoredName) : null;
        return path == null ? NotFound(new { message = "File not found." })
            : PhysicalFile(path, file.ContentType, file.OriginalName);
    }
}
