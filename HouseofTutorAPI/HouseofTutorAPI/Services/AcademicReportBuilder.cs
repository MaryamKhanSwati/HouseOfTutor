using System.Globalization;
using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

public sealed record ThresholdDto(decimal Weak, decimal Strong);
public sealed record TrendDto(string Status, decimal? Change);

public sealed record SummaryDto(
    int TotalAssessments, int Attempted, decimal? AveragePercentage, decimal? HighestPercentage,
    decimal? LowestPercentage, string? HighestMarks, string? LowestMarks, int Passed, int Failed, int Absent,
    int PendingAssignments, int CompletedAssignments, TrendDto Trend);

public sealed record SubjectDto(
    int CourseId, string CourseTitle, decimal? Average, int Assessments, int Passed, int Failed, bool IsWeak,
    TrendDto Trend, decimal? MidTerm, decimal? Final, decimal? MidToFinalChange);

public sealed record TopicDto(
    int TopicId, string TopicName, int CourseId, string CourseTitle, decimal Average, int Assessments,
    string Status, bool Completed, string? Recommendation);

public sealed record MonthDto(string Month, decimal Average, int Assessments, int Passed, int Failed);

public sealed record ResultDto(
    int AssessmentId, string Title, string Type, int CourseId, string CourseTitle, string TutorName,
    DateOnly Date, decimal TotalMarks, decimal PassingMarks, decimal? ObtainedMarks, bool IsAbsent,
    decimal? Percentage, bool? Passed, string? Feedback, bool IsRetake, int RetakeOfId, bool Counted);

public sealed record AssignmentDto(
    int AssessmentId, string Title, string CourseTitle, DateTime? Deadline, string Status);

public sealed record AcademicReportDto(
    int StudentId, string StudentName, DateTime GeneratedAt, ThresholdDto Thresholds, SummaryDto Summary,
    List<SubjectDto> Subjects, List<TopicDto> Topics, List<MonthDto> Monthly, List<ResultDto> Results,
    List<AssignmentDto> Assignments);

/// <summary>One report shape for the student, tutor, parent and admin views and the PDF.</summary>
public sealed class AcademicReportBuilder
{
    private readonly HouseofTutorContext db;
    public AcademicReportBuilder(HouseofTutorContext db) => this.db = db;

    /// <param name="tutorId">When set, only that tutor's assessments are included.</param>
    public async Task<AcademicReportDto?> Build(int studentId, int? tutorId = null)
    {
        var name = await (from s in db.Students.AsNoTracking()
                          join u in db.Users.AsNoTracking() on s.UserId equals u.UserId
                          where s.StudentId == studentId
                          select u.FullName ?? "Student").FirstOrDefaultAsync();
        if (name == null) return null;

        var settings = await db.Settings();
        var all = await db.Results(new[] { studentId }, tutorId);
        var counted = AcademicCalculator.Effective(all, settings.RetakePolicy);
        var countedIds = counted.Select(r => r.AssessmentId).ToHashSet();
        var courses = await db.CourseTitles(all.Select(r => r.CourseId));
        var tutors = await db.TutorNames(all.Select(r => r.TutorId));
        string Course(int id) => courses.GetValueOrDefault(id, "Untitled course");

        var marked = counted.Where(r => r.Percentage != null).ToList();

        var assignmentRows = await db.AssessmentStudents.AsNoTracking()
            .Where(s => s.StudentId == studentId && s.Assessment.Status != "Draft"
                        && s.Assessment.AssessmentType == "Assignment"
                        && (tutorId == null || s.Assessment.TutorId == tutorId))
            .Select(s => new
            {
                s.AssessmentId,
                s.Assessment.Title,
                s.Assessment.CourseId,
                s.Assessment.SubmissionDeadline,
                s.SubmittedAt,
                s.IsLate,
                s.ReviewedAt,
                s.ResultPublishedAt
            }).ToListAsync();
        var assignments = assignmentRows
            .OrderByDescending(a => a.SubmissionDeadline)
            .Select(a => new AssignmentDto(a.AssessmentId, a.Title, Course(a.CourseId), a.SubmissionDeadline,
                AcademicCalculator.AssignmentStatus(a.SubmittedAt, a.IsLate, a.ReviewedAt, a.ResultPublishedAt)))
            .ToList();

        var highest = marked.MaxBy(r => r.Percentage);
        var lowest = marked.MinBy(r => r.Percentage);
        var trend = AcademicCalculator.OverallTrend(counted, settings.TrendMargin);
        var submitted = assignmentRows.Where(a => a.SubmittedAt != null).Select(a => a.AssessmentId).ToHashSet();

        var summary = new SummaryDto(
            counted.Count,
            counted.Count(r => r.Percentage != null || submitted.Contains(r.AssessmentId)),
            AcademicCalculator.Average(marked.Select(r => r.Percentage!.Value)),
            highest?.Percentage, lowest?.Percentage,
            highest == null ? null : $"{highest.Obtained:0.##}/{highest.Total:0.##}",
            lowest == null ? null : $"{lowest.Obtained:0.##}/{lowest.Total:0.##}",
            marked.Count(r => r.Passed == true), marked.Count(r => r.Passed == false),
            counted.Count(r => r.IsAbsent),
            assignments.Count(a => a.Status == "Pending"), assignments.Count(a => a.Status != "Pending"),
            new TrendDto(trend.Status, trend.Change));

        var subjects = counted.GroupBy(r => r.CourseId).Select(g =>
        {
            var values = g.Where(r => r.Percentage != null).ToList();
            var average = AcademicCalculator.Average(values.Select(r => r.Percentage!.Value));
            var t = AcademicCalculator.Trend(g, settings.TrendMargin);
            decimal? Exam(string type) => values.Where(r => r.Type == type)
                .OrderBy(r => r.Date).ThenBy(r => r.AssessmentId).LastOrDefault()?.Percentage;
            var mid = Exam("MidTerm");
            var final = Exam("Final");
            return new SubjectDto(g.Key, Course(g.Key), average, g.Count(),
                values.Count(r => r.Passed == true), values.Count(r => r.Passed == false),
                average < settings.WeakThreshold, new TrendDto(t.Status, t.Change),
                mid, final, final - mid);
        }).OrderBy(s => s.CourseTitle).ToList();

        var topics = await Topics(studentId, marked, settings, Course);

        var monthly = marked.GroupBy(r => new { r.Date.Year, r.Date.Month })
            .OrderBy(g => g.Key.Year).ThenBy(g => g.Key.Month)
            .Select(g => new MonthDto(
                new DateOnly(g.Key.Year, g.Key.Month, 1).ToString("yyyy-MM", CultureInfo.InvariantCulture),
                AcademicCalculator.Average(g.Select(r => r.Percentage!.Value))!.Value, g.Count(),
                g.Count(r => r.Passed == true), g.Count(r => r.Passed == false)))
            .ToList();

        var results = all.Where(r => r.IsPublished)
            .OrderByDescending(r => r.Date).ThenByDescending(r => r.AssessmentId)
            .Select(r => new ResultDto(r.AssessmentId, r.Title, r.Type, r.CourseId, Course(r.CourseId),
                tutors.GetValueOrDefault(r.TutorId, "Tutor"), r.Date, r.Total, r.Passing, r.Obtained, r.IsAbsent,
                r.Percentage, r.Passed, r.Feedback, r.RootId != r.AssessmentId, r.RootId,
                countedIds.Contains(r.AssessmentId)))
            .ToList();

        return new AcademicReportDto(studentId, name, PakistanTime.Now(),
            new ThresholdDto(settings.WeakThreshold, settings.StrongThreshold),
            summary, subjects, topics, monthly, results, assignments);
    }

    private async Task<List<TopicDto>> Topics(int studentId, List<AcademicResult> marked,
        AcademicSetting settings, Func<int, string> course)
    {
        var rows = marked.SelectMany(r => r.TopicIds.Select(t => (TopicId: t, Result: r))).ToList();
        var ids = rows.Select(r => r.TopicId).Distinct().ToList();
        var names = await db.CourseTopics.AsNoTracking().Where(t => ids.Contains(t.TopicId))
            .ToDictionaryAsync(t => t.TopicId, t => t.TopicName);
        // "Completed" means the student attended a class where the topic was covered.
        var completed = (await (
            from a in db.GroupClassAttendances.AsNoTracking()
            join t in db.GroupClassTopics.AsNoTracking() on a.GroupClassId equals t.GroupClassId
            where a.StudentId == studentId && (a.AttendanceStatus == "Present" || a.AttendanceStatus == "Late")
            select t.TopicId).Distinct().ToListAsync()).ToHashSet();

        return rows.GroupBy(r => r.TopicId).Select(g =>
        {
            var average = AcademicCalculator.Average(g.Select(x => x.Result.Percentage!.Value))!.Value;
            var status = AcademicCalculator.TopicStatus(average, settings.WeakThreshold, settings.StrongThreshold);
            var name = names.GetValueOrDefault(g.Key, "Topic");
            var courseId = g.First().Result.CourseId;
            return new TopicDto(g.Key, name, courseId, course(courseId), average, g.Count(), status,
                completed.Contains(g.Key),
                status == "Weak" ? $"Revise \"{name}\" and do extra practice before the next assessment." : null);
        }).OrderBy(t => t.CourseTitle).ThenBy(t => t.Average).ToList();
    }

    public static byte[] Pdf(AcademicReportDto report)
    {
        static object? Pct(decimal? v) => v == null ? "-" : $"{v:0.##}%";
        var summary = new List<(string, object?)>
        {
            ("Student", report.StudentName),
            ("Student ID", report.StudentId.ToString(CultureInfo.InvariantCulture)),
            ("Generated", report.GeneratedAt.ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture)),
            ("Overall percentage", Pct(report.Summary.AveragePercentage)),
            ("Passed / Failed / Absent", $"{report.Summary.Passed} / {report.Summary.Failed} / {report.Summary.Absent}"),
            ("Progress", report.Summary.Trend.Change == null
                ? "Not enough results yet"
                : $"{report.Summary.Trend.Status} ({report.Summary.Trend.Change:+0.##;-0.##;0} points)")
        };
        var tables = new List<ReportTable>
        {
            new("Subject performance", new[] { "Subject", "Average", "Passed", "Failed", "Mid-Term", "Final", "Trend" },
                report.Subjects.Select(s => new object?[]
                {
                    s.CourseTitle, Pct(s.Average), s.Passed.ToString(), s.Failed.ToString(), Pct(s.MidTerm),
                    Pct(s.Final), s.Trend.Status
                }).ToList()),
            new("Assessment results", new[] { "Date", "Subject", "Assessment", "Type", "Marks", "Percent", "Result" },
                report.Results.Select(r => new object?[]
                {
                    r.Date, r.CourseTitle, r.IsRetake ? r.Title + " (retake)" : r.Title, r.Type,
                    r.IsAbsent ? "-" : $"{r.ObtainedMarks:0.##}/{r.TotalMarks:0.##}", Pct(r.Percentage),
                    r.IsAbsent ? "Absent" : r.Passed == true ? "Passed" : "Failed"
                }).ToList()),
            new("Topic performance", new[] { "Subject", "Topic", "Average", "Status" },
                report.Topics.Select(t => new object?[] { t.CourseTitle, t.TopicName, Pct(t.Average), t.Status })
                    .ToList()),
            new("Weak topics", new[] { "Topic", "Average" },
                report.Topics.Where(t => t.Status == "Weak")
                    .Select(t => new object?[] { t.TopicName, Pct(t.Average) }).ToList())
        };
        // The shared writer limits a cell to 24 characters, so feedback becomes one short line per row.
        tables.Add(new ReportTable("Tutor feedback", new[] { "Assessment", "Comment" },
            report.Results.Where(r => !string.IsNullOrWhiteSpace(r.Feedback))
                .SelectMany(r => Wrap(r.Feedback!, 24).Select((line, i) =>
                    new object?[] { i == 0 ? r.Title : "", line }))
                .ToList()));
        return ReportExporter.Pdf(new FinancialReport("House of Tutor - Academic Progress Report", summary, tables));
    }

    private static IEnumerable<string> Wrap(string text, int width)
    {
        var line = "";
        foreach (var word in text.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries))
        {
            var rest = word;
            if (line.Length > 0 && line.Length + 1 + rest.Length > width) { yield return line; line = ""; }
            while (rest.Length > width) { yield return rest[..width]; rest = rest[width..]; }
            line = line.Length == 0 ? rest : line + " " + rest;
        }
        if (line.Length > 0) yield return line;
    }
}
