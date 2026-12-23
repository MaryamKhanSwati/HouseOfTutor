using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

public sealed record AcademicSettingInput(
    decimal WeakThreshold, decimal StrongThreshold, decimal TrendMargin, int DeadlineReminderHours,
    string? RetakePolicy);

/// <summary>Admin monitoring. There is deliberately no endpoint here that changes marks.</summary>
[ApiController]
[Route("api/admin/academics")]
[Authorize(Roles = "Admin")]
public sealed class AdminAcademicsController : ControllerBase
{
    private readonly HouseofTutorContext db;
    private readonly AcademicReportBuilder reports;

    public AdminAcademicsController(HouseofTutorContext db, AcademicReportBuilder reports)
    {
        this.db = db;
        this.reports = reports;
    }

    private async Task<object> Data()
    {
        var settings = await db.Settings();
        var assessments = await db.Assessments.AsNoTracking().Select(a => new
        {
            a.AssessmentId,
            a.TutorId,
            a.CourseId,
            a.AssessmentType,
            a.Status,
            pending = a.Students.Count(s => s.ResultPublishedAt == null),
            published = a.Students.Count(s => s.ResultPublishedAt != null)
        }).ToListAsync();
        var effective = AcademicCalculator.Effective(await db.Results(), settings.RetakePolicy);
        var marked = effective.Where(r => r.Percentage != null).ToList();
        var courses = await db.CourseTitles(assessments.Select(a => a.CourseId));
        var tutors = await db.TutorNames(assessments.Select(a => a.TutorId));
        var names = await db.StudentNames(effective.Select(r => r.StudentId).Distinct());
        var topicNames = await db.TopicNames(marked.SelectMany(r => r.TopicIds).Distinct());

        decimal? Mean(IEnumerable<AcademicResult> rows) =>
            AcademicCalculator.Average(rows.Where(r => r.Percentage != null).Select(r => r.Percentage!.Value));
        decimal? PassRate(IReadOnlyCollection<AcademicResult> rows) => rows.Count == 0 ? null
            : Math.Round(100m * rows.Count(r => r.Passed == true) / rows.Count, 2);

        return new
        {
            totals = new
            {
                assessments = assessments.Count,
                draft = assessments.Count(a => a.Status == "Draft"),
                published = assessments.Count(a => a.Status == "Published"),
                closed = assessments.Count(a => a.Status == "Closed"),
                publishedResults = assessments.Sum(a => a.published),
                pendingResults = assessments.Where(a => a.Status != "Draft").Sum(a => a.pending),
                students = names.Count,
                averagePercentage = Mean(marked),
                passRate = PassRate(marked),
                byType = assessments.GroupBy(a => a.AssessmentType).Select(g => new { type = g.Key, count = g.Count() })
            },
            subjects = assessments.GroupBy(a => a.CourseId).Select(g =>
            {
                var rows = marked.Where(r => r.CourseId == g.Key).ToList();
                return new
                {
                    courseId = g.Key,
                    courseTitle = courses.GetValueOrDefault(g.Key, "Untitled course"),
                    assessments = g.Count(),
                    results = rows.Count,
                    average = Mean(rows),
                    passRate = PassRate(rows)
                };
            }).OrderBy(s => s.courseTitle),
            tutors = assessments.GroupBy(a => a.TutorId).Select(g => new
            {
                tutorId = g.Key,
                name = tutors.GetValueOrDefault(g.Key, "Tutor"),
                assessments = g.Count(),
                draft = g.Count(a => a.Status == "Draft"),
                publishedResults = g.Sum(a => a.published),
                pendingResults = g.Where(a => a.Status != "Draft").Sum(a => a.pending),
                average = Mean(marked.Where(r => r.TutorId == g.Key))
            }).OrderBy(t => t.name),
            students = effective.GroupBy(r => r.StudentId).Select(g =>
            {
                var trend = AcademicCalculator.OverallTrend(g, settings.TrendMargin);
                var average = Mean(g);
                return new
                {
                    studentId = g.Key,
                    name = names.GetValueOrDefault(g.Key, "Student"),
                    average,
                    results = g.Count(r => r.Percentage != null),
                    trend = trend.Status,
                    isWeak = average < settings.WeakThreshold,
                    consistentlyWeak = g.GroupBy(r => r.CourseId)
                        .Any(c => AcademicCalculator.ConsistentlyWeak(c, settings.WeakThreshold))
                };
            }).OrderBy(s => s.average ?? 101),
            weakTopics = marked.SelectMany(r => r.TopicIds.Select(t => (TopicId: t, Result: r)))
                .GroupBy(x => x.TopicId).Select(g =>
                {
                    var perStudent = g.GroupBy(x => x.Result.StudentId)
                        .Select(s => s.Average(x => x.Result.Percentage!.Value)).ToList();
                    return new
                    {
                        topicId = g.Key,
                        topicName = topicNames.GetValueOrDefault(g.Key, "Topic"),
                        courseTitle = courses.GetValueOrDefault(g.First().Result.CourseId, "Untitled course"),
                        average = AcademicCalculator.Average(g.Select(x => x.Result.Percentage!.Value)),
                        students = perStudent.Count,
                        weakStudents = perStudent.Count(v => v < settings.WeakThreshold)
                    };
                }).Where(t => t.weakStudents > 0).OrderByDescending(t => t.weakStudents).ThenBy(t => t.average)
        };
    }

    [HttpGet("overview")]
    public async Task<IActionResult> Overview() => Ok(await Data());

    /// <summary>The overview as a PDF.</summary>
    [HttpGet("report.pdf")]
    public async Task<IActionResult> Report()
    {
        var data = System.Text.Json.JsonSerializer.SerializeToElement(await Data());
        static string Cell(System.Text.Json.JsonElement row, string name) =>
            row.GetProperty(name).ValueKind == System.Text.Json.JsonValueKind.Null ? "-" : row.GetProperty(name).ToString();
        ReportTable Table(string title, string source, params (string Header, string Field)[] columns) =>
            new(title, columns.Select(c => c.Header).ToArray(), data.GetProperty(source).EnumerateArray()
                .Select(row => columns.Select(c => (object?)Cell(row, c.Field)).ToArray()).ToList());
        var totals = data.GetProperty("totals");
        var summary = new List<(string, object?)>
        {
            ("Generated", PakistanTime.Now().ToString("yyyy-MM-dd HH:mm")),
            ("Assessments", Cell(totals, "assessments")),
            ("Published results", Cell(totals, "publishedResults")),
            ("Pending results", Cell(totals, "pendingResults")),
            ("Average percentage", Cell(totals, "averagePercentage")),
            ("Pass rate", Cell(totals, "passRate"))
        };
        var tables = new List<ReportTable>
        {
            Table("Subjects", "subjects", ("Subject", "courseTitle"), ("Assessments", "assessments"),
                ("Average", "average"), ("Pass rate", "passRate")),
            Table("Tutor activity", "tutors", ("Tutor", "name"), ("Assessments", "assessments"),
                ("Published", "publishedResults"), ("Pending", "pendingResults"), ("Average", "average")),
            Table("Students", "students", ("Student", "name"), ("Results", "results"), ("Average", "average"),
                ("Trend", "trend"), ("Weak 3 in row", "consistentlyWeak")),
            Table("Weak topics", "weakTopics", ("Subject", "courseTitle"), ("Topic", "topicName"),
                ("Average", "average"), ("Weak students", "weakStudents"))
        };
        return File(ReportExporter.Pdf(new FinancialReport("House of Tutor - Academic Performance", summary, tables)),
            "application/pdf", "academic-performance.pdf");
    }

    [HttpGet("students/{studentId:int}")]
    public async Task<IActionResult> Student(int studentId)
    {
        var report = await reports.Build(studentId);
        return report == null ? NotFound(new { message = "Student not found." }) : Ok(report);
    }

    [HttpGet("students/{studentId:int}/pdf")]
    public async Task<IActionResult> StudentPdf(int studentId)
    {
        var report = await reports.Build(studentId);
        return report == null ? NotFound(new { message = "Student not found." })
            : File(AcademicReportBuilder.Pdf(report), "application/pdf", $"progress-report-{studentId}.pdf");
    }

    [HttpGet("settings")]
    public async Task<IActionResult> Settings() => Ok(await db.Settings());

    [HttpPut("settings")]
    public async Task<IActionResult> SaveSettings(AcademicSettingInput input)
    {
        if (input.WeakThreshold < 0 || input.WeakThreshold > 100 || input.StrongThreshold > 100)
            return BadRequest(new { message = "Thresholds must be between 0 and 100." });
        if (input.StrongThreshold < input.WeakThreshold)
            return BadRequest(new { message = "The strong threshold cannot be below the weak threshold." });
        if (input.TrendMargin < 0 || input.TrendMargin > 100)
            return BadRequest(new { message = "The trend margin must be between 0 and 100." });
        if (input.DeadlineReminderHours < 1 || input.DeadlineReminderHours > 720)
            return BadRequest(new { message = "Reminder hours must be between 1 and 720." });
        if (input.RetakePolicy is not ("Latest" or "Best" or "Original"))
            return BadRequest(new { message = "Retake policy must be Latest, Best or Original." });

        var settings = await db.AcademicSettings.FirstOrDefaultAsync();
        if (settings == null) return Conflict(new { message = "Run the academic database script first." });
        settings.WeakThreshold = input.WeakThreshold;
        settings.StrongThreshold = input.StrongThreshold;
        settings.TrendMargin = input.TrendMargin;
        settings.DeadlineReminderHours = input.DeadlineReminderHours;
        settings.RetakePolicy = input.RetakePolicy;
        settings.UpdatedByUserId = User.UserId();
        settings.UpdatedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        return Ok(new { message = "Settings saved." });
    }
}
