using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

/// <summary>
/// Student and tutor performance reports built from the existing database
/// tables. No performance table or migration is required.
/// </summary>
[ApiController]
[Route("api/performance")]
public sealed class PerformanceController : ControllerBase
{
    private readonly HouseofTutorContext db;
    private readonly PerformanceReportService performance;

    public PerformanceController(HouseofTutorContext db, PerformanceReportService performance)
    {
        this.db = db;
        this.performance = performance;
    }

    /// <summary>The signed-in student's own performance report.</summary>
    [HttpGet("mine")]
    [Authorize(Roles = "Student")]
    public async Task<IActionResult> Mine(CancellationToken cancellationToken)
    {
        var userId = User.UserId();
        if (userId == null) return Unauthorized(new { message = "Invalid login session." });

        var studentId = await db.Students.AsNoTracking()
            .Where(s => s.UserId == userId)
            .Select(s => (int?)s.StudentId)
            .FirstOrDefaultAsync(cancellationToken);
        if (studentId == null) return NotFound(new { message = "Student not found." });

        var report = await performance.BuildReport(studentId.Value, null, cancellationToken);
        return report == null ? NotFound(new { message = "Student not found." }) : Ok(report);
    }

    /// <summary>Students available to the signed-in tutor.</summary>
    [HttpGet("students")]
    [Authorize(Roles = "Tutor")]
    public async Task<IActionResult> Students(CancellationToken cancellationToken)
    {
        var tutor = await CurrentTutor(cancellationToken);
        if (tutor == null) return NotFound(new { message = "Tutor not found." });

        return Ok(await performance.GetStudents(tutor.TutorId, cancellationToken));
    }

    /// <summary>A performance report for one of the tutor's students.</summary>
    [HttpGet("students/{studentId:int}")]
    [Authorize(Roles = "Tutor")]
    public async Task<IActionResult> StudentReport(
        int studentId,
        CancellationToken cancellationToken)
    {
        var tutor = await CurrentTutor(cancellationToken);
        if (tutor == null) return NotFound(new { message = "Tutor not found." });
        if (!await performance.CanAccessStudent(tutor.TutorId, studentId, cancellationToken))
            return NotFound(new { message = "Student not found for this tutor." });

        var report = await performance.BuildReport(studentId, tutor.TutorId, cancellationToken);
        return report == null ? NotFound(new { message = "Student not found." }) : Ok(report);
    }

    private async Task<Tutor?> CurrentTutor(CancellationToken cancellationToken)
    {
        var userId = User.UserId();
        if (userId == null) return null;
        return await db.Tutors.AsNoTracking()
            .FirstOrDefaultAsync(t => t.UserId == userId, cancellationToken);
    }

    public class PerformanceReportDto
    {
        public int StudentId { get; set; }
        public string StudentName { get; set; } = "Student";
        public double AttendancePercentage { get; set; }
        public int AttendanceRecords { get; set; }
        public double? AverageMarks { get; set; }
        public int GradedCourses { get; set; }
        public int TotalClasses { get; set; }
        public int CompletedClasses { get; set; }
        public List<PerformanceCourseDto> Courses { get; set; } = new();
        public List<PerformanceMarkDto> Marks { get; set; } = new();
        public List<PerformanceAttendanceDto> Attendance { get; set; } = new();
        public List<PerformanceNoteDto> Notes { get; set; } = new();
    }

    public class PerformanceCourseDto
    {
        public int CourseId { get; set; }
        public string CourseTitle { get; set; } = "Untitled course";
        public string? Grade { get; set; }
        public double? GradePercentage { get; set; }
        public int TotalClasses { get; set; }
        public int CompletedClasses { get; set; }
        public int RemainingClasses { get; set; }
        public double CompletionPercentage { get; set; }
        public int AttendanceRecords { get; set; }
        public double AttendancePercentage { get; set; }
    }

    public class PerformanceMarkDto
    {
        public int CourseId { get; set; }
        public string Title { get; set; } = string.Empty;
        public string AssessmentType { get; set; } = "Course grade";
        public double? MarksObtained { get; set; }
        public int TotalMarks { get; set; } = 100;
        public DateTime? AssessmentDate { get; set; }
        public string? Grade { get; set; }
    }

    public class PerformanceAttendanceDto
    {
        public int CourseId { get; set; }
        public string CourseTitle { get; set; } = string.Empty;
        public string AttendanceStatus { get; set; } = string.Empty;
        public DateTime? MarkedAt { get; set; }
        public DateTime? ClassDate { get; set; }
        public string ClassType { get; set; } = string.Empty;
        public string? Remarks { get; set; }
    }

    public class PerformanceNoteDto
    {
        public int CourseId { get; set; }
        public string CourseTitle { get; set; } = string.Empty;
        public string Note { get; set; } = string.Empty;
        public DateTime? CreatedAt { get; set; }
        public string? TutorName { get; set; }
        public int? Rating { get; set; }
    }

    public sealed class PerformanceStudentDto
    {
        public int StudentId { get; set; }
        public string Name { get; set; } = "Student";
    }

}