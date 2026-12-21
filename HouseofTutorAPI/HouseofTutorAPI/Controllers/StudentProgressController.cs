using System.Security.Claims;
using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

[ApiController]
[Route("api/student/progress")]
[Authorize(Roles = "Student")]
public class StudentProgressController : ControllerBase
{
    private readonly HouseofTutorContext db;
    public StudentProgressController(HouseofTutorContext db) => this.db = db;

    [HttpGet]
    public async Task<IActionResult> Get(CancellationToken cancellationToken)
    {
        if (!int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var userId))
            return Unauthorized();
        var studentId = await db.Students.AsNoTracking().Where(s => s.UserId == userId)
            .Select(s => (int?)s.StudentId).FirstOrDefaultAsync(cancellationToken);
        if (studentId == null) return NotFound(new { message = "Student not found" });

        // Request is the source used by the existing mark-class-complete endpoint.
        // Accepted and Complete are actual bookings; replaced/cancelled requests
        // and pending tutor offers must not be counted as additional classes.
        var classes = await db.Requests.AsNoTracking()
            .Where(r => r.StudentId == studentId && r.CourseId != null &&
                        (r.Status == "Accepted" || r.Status == "Complete"))
            .GroupBy(r => new { r.CourseId, r.Course!.CourseTitle })
            .Select(g => new {
                courseId = g.Key.CourseId!.Value,
                courseTitle = g.Key.CourseTitle,
                totalClasses = g.Count(),
                completedClasses = g.Count(r => r.Status == "Complete")
            }).ToListAsync(cancellationToken);

        var feedback = await db.Feedbacks.AsNoTracking()
            .Where(f => f.StudentId == studentId && f.CourseId != null && f.FeedbackBy == "Tutor")
            .Select(f => new { f.CourseId, f.Rating, f.Comment, f.FeedbackDate })
            .ToListAsync(cancellationToken);

        var result = classes.OrderBy(c => c.courseTitle).Select(c => {
            var courseFeedback = feedback.Where(f => f.CourseId == c.courseId).ToList();
            var ratings = courseFeedback.Where(f => f.Rating.HasValue).Select(f => f.Rating!.Value).ToList();
            return new
            {
                c.courseId,
                courseTitle = c.courseTitle ?? "Untitled course",
                c.totalClasses,
                c.completedClasses,
                remainingClasses = c.totalClasses - c.completedClasses,
                completionPercentage = c.totalClasses == 0 ? 0 : Math.Round(100.0 * c.completedClasses / c.totalClasses, 1),
                averageTutorRating = ratings.Count == 0 ? (double?)null : Math.Round(ratings.Average(), 1),
                tutorRatingCount = ratings.Count,
                tutorComments = courseFeedback.Where(f => !string.IsNullOrWhiteSpace(f.Comment))
                    .OrderByDescending(f => f.FeedbackDate).Take(3).Select(f => f.Comment).ToList()
            };
        });
        return Ok(result);
    }
}
