using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Security.Claims;

namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class ReminderController : ControllerBase
    {
        private readonly HouseofTutorDbContext db;

        // is the background ClassReminderService registered in Program.cs?
        private readonly bool _backgroundServiceRegistered;

        public ReminderController(
            HouseofTutorDbContext _db,
            IEnumerable<IHostedService> hostedServices)
        {
            db = _db;

            _backgroundServiceRegistered = hostedServices
                .OfType<ClassReminderService>()
                .Any();
        }

        // ==========================================================
        // POST api/Reminder/accept
        // Body: { "requestId": 123 }
        //
        // The logged-in Tutor or Student accepts the reminder.
        // After acceptance the backend NEVER sends this reminder
        // to that person again.
        // ==========================================================
        [HttpPost("accept")]
        public async Task<IActionResult> Accept([FromBody] AcceptReminderDto dto)
        {
            if (dto == null || dto.RequestId <= 0)
            {
                return BadRequest(new
                {
                    message = "requestId is required"
                });
            }

            var userIdClaim =
                User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
            {
                return Unauthorized(new
                {
                    message = "Invalid token"
                });
            }

            int userId = int.Parse(userIdClaim.Value);

            // ================================================
            // WHO IS CALLING ?
            // ================================================
            string role;
            int? tutorId = null;
            int? studentId = null;

            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor != null)
            {
                role = "Tutor";
                tutorId = tutor.TutorId;
            }
            else
            {
                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor or Student not found"
                    });
                }

                role = "Student";
                studentId = student.StudentId;
            }

            // ================================================
            // FIND THIS PERSON'S REMINDER
            // ================================================
            var reminder = await db.ClassReminders
                .FirstOrDefaultAsync(r =>
                    r.RequestId == dto.RequestId &&
                    r.RecipientRole == role);

            if (reminder == null)
            {
                return NotFound(new
                {
                    message = "No reminder found for this class"
                });
            }

            // ================================================
            // IDEMPOTENT: accepting twice is fine,
            // still no more reminders afterwards
            // ================================================
            if (reminder.IsAccepted)
            {
                return Ok(new
                {
                    message = "Reminder already accepted",
                    requestId = dto.RequestId,
                    role,
                    alreadyAccepted = true
                });
            }

            reminder.IsAccepted = true;
            reminder.AcceptedAt = DateTime.Now;

            await db.SaveChangesAsync();

            // ================================================
            // HAVE BOTH PARTIES ACCEPTED ?
            // (both accepted => nothing can ever be sent again)
            // ================================================
            var allReminders = await db.ClassReminders
                .Where(r => r.RequestId == dto.RequestId)
                .ToListAsync();

            bool bothAccepted =
                allReminders.Count == 2 &&
                allReminders.All(r => r.IsAccepted);

            return Ok(new
            {
                message = "Reminder accepted successfully",
                requestId = dto.RequestId,
                role,
                bothAccepted
            });
        }

        // ==========================================================
        // GET api/Reminder/pending
        //
        // Un-accepted reminders of the logged-in Tutor / Student.
        // The app polls this endpoint and shows the reminder popup
        // (with "Accept" button -> POST api/Reminder/accept).
        // ==========================================================
        [HttpGet("pending")]
        public async Task<IActionResult> Pending()
        {
            var userIdClaim =
                User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
            {
                return Unauthorized(new { message = "Invalid token" });
            }

            int userId = int.Parse(userIdClaim.Value);

            // ================================================
            // SAFETY NET (backend fix):
            // create / re-send every DUE reminder right here,
            // so rows appear in Class_Reminder even when the
            // background service is not running. Throttled to
            // once per 15 seconds across all requests.
            // ================================================
            if (ClassReminderEngine.TryThrottle(
                    TimeSpan.FromSeconds(15)))
            {
                try
                {
                    await ClassReminderEngine
                        .EnsureDueRemindersAsync(db, DateTime.Now);
                }
                catch (Exception ex)
                {
                    System.Diagnostics.Debug.WriteLine(
                        $"Reminder engine error: {ex.Message}");
                }
            }

            // ================================================
            // WHO IS CALLING ?
            // ================================================
            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t => t.UserId == userId);

            var studentId = (int?)null;
            var tutorId = (int?)null;

            if (tutor != null)
            {
                tutorId = tutor.TutorId;
            }
            else
            {
                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor or Student not found"
                    });
                }

                studentId = student.StudentId;
            }

            // ================================================
            // ONLY unaccepted reminders of this person
            // ================================================
            var query = db.ClassReminders
                .Where(r => !r.IsAccepted);

            query = tutorId != null
                ? query.Where(r =>
                    r.RecipientRole == "Tutor" &&
                    r.TutorId == tutorId)
                : query.Where(r =>
                    r.RecipientRole == "Student" &&
                    r.StudentId == studentId);

            var reminders = await query
                .Include(r => r.Request)
                    .ThenInclude(r => r!.Course)
                .Include(r => r.Request)
                    .ThenInclude(r => r!.Student)
                    .ThenInclude(s => s!.User)
                .Include(r => r.Request)
                    .ThenInclude(r => r!.Tutor)
                    .ThenInclude(t => t!.User)
                .ToListAsync();

            var now = DateTime.Now;

            var result = reminders
                .Select(r =>
                {
                    ClassTimeHelper.TryGetClassStart(
                        r.Request?.ClassDate,
                        r.Request?.Time,
                        r.Request?.Day,
                        now,
                        out var classStart);

                    return new
                    {
                        reminderId = r.ReminderId,
                        requestId = r.RequestId,
                        recipientRole = r.RecipientRole,

                        courseTitle = r.Request?.Course?.CourseTitle,
                        day = r.Request?.Day,
                        time = r.Request?.Time,
                        classDate = r.Request?.ClassDate?.ToString("yyyy-MM-dd"),
                        classStart = classStart == default
                            ? (DateTime?)null
                            : classStart,
                        minutesUntilClass = classStart == default
                            ? (int?)null
                            : (int)Math.Round((classStart - now).TotalMinutes),

                        sentCount = r.SentCount,
                        lastSentAt = r.LastSentAt,

                        tutorName = r.Request?.Tutor?.User?.FullName,
                        studentName = r.Request?.Student?.User?.FullName
                    };
                })
                // drop reminders whose class already started
                .Where(x =>
                    x.minutesUntilClass != null &&
                    x.minutesUntilClass >= 0)
                .ToList();

            return Ok(new
            {
                count = result.Count,
                reminders = result
            });
        }

        // ==========================================================
        // GET api/Reminder/status/{requestId}
        //
        // Shows who has accepted. When bothAccepted = true the
        // backend will never send this reminder again.
        // ==========================================================
        [HttpGet("status/{requestId:int}")]
        public async Task<IActionResult> Status(int requestId)
        {
            var reminders = await db.ClassReminders
                .Where(r => r.RequestId == requestId)
                .ToListAsync();

            if (reminders.Count == 0)
            {
                return NotFound(new
                {
                    message = "No reminders found for this class"
                });
            }

            bool tutorAccepted = reminders.Any(r =>
                r.RecipientRole == "Tutor" && r.IsAccepted);

            bool studentAccepted = reminders.Any(r =>
                r.RecipientRole == "Student" && r.IsAccepted);

            return Ok(new
            {
                requestId,
                tutorAccepted,
                studentAccepted,
                bothAccepted = tutorAccepted && studentAccepted,

                reminders = reminders.Select(r => new
                {
                    r.ReminderId,
                    r.RecipientRole,
                    r.SentCount,
                    r.LastSentAt,
                    r.IsAccepted,
                    r.AcceptedAt
                })
            });
        }

        // ==========================================================
        // GET /api/Reminder/diagnostics
        //
        // TELLS YOU WHY a class has no reminder:
        //   - background service registered? running? last error?
        //   - for each Accepted class: parsed start time, whether
        //     it is inside the 15-minute window, and the exact
        //     skip reason (or "DUE").
        // ==========================================================
        [HttpGet("diagnostics")]
        public async Task<IActionResult> Diagnostics()
        {
            var now = DateTime.Now;

            // ================================================
            // CLASSES THE ENGINE LOOKS AT + any class today
            // (so a wrong status / missing id still shows up)
            // ================================================
            var today = DateOnly.FromDateTime(now);

            var classes = await db.Requests
                .Where(r =>
                    (r.Status == "Accepted" &&
                     r.StudentId != null &&
                     r.TutorId != null) ||
                    r.ClassDate == today)
                .Select(r => new
                {
                    r.RequestId,
                    r.Status,
                    r.ClassDate,
                    r.Time,
                    r.Day,
                    r.StudentId,
                    r.TutorId
                })
                .OrderBy(r => r.ClassDate)
                .Take(30)
                .ToListAsync();

            var report = new List<object>();

            foreach (var c in classes)
            {
                DateTime? classStart = null;
                string? skipReason;
                bool inWindow = false;

                if (c.Status != "Accepted")
                {
                    skipReason =
                        $"SKIPPED: status is '{c.Status}' " +
                        "(engine only sends for 'Accepted')";
                }
                else if (c.StudentId == null || c.TutorId == null)
                {
                    skipReason =
                        "SKIPPED: student_id or tutor_id is NULL";
                }
                else if (string.IsNullOrWhiteSpace(c.Time))
                {
                    skipReason = "SKIPPED: Request.time is NULL/empty";
                }
                else if (!ClassTimeHelper.TryGetClassStart(
                        c.ClassDate,
                        c.Time,
                        c.Day,
                        now,
                        out var cs))
                {
                    skipReason =
                        "SKIPPED: time/day could not be parsed " +
                        $"(time = '{c.Time}', day = '{c.Day}')";
                }
                else
                {
                    classStart = cs;

                    var windowStart =
                        cs.AddMinutes(-ClassReminderEngine.LeadMinutes);

                    if (now < windowStart)
                    {
                        skipReason =
                            "too early - window opens at " +
                            $"{windowStart:yyyy-MM-dd HH:mm} " +
                            $"(in {Math.Ceiling((cs - now).TotalMinutes)} min)";
                    }
                    else if (now >= cs)
                    {
                        skipReason = "SKIPPED: class already started";
                    }
                    else
                    {
                        skipReason = "DUE - a reminder must be sent now";
                        inWindow = true;
                    }
                }

                var reminders = await db.ClassReminders
                    .Where(r => r.RequestId == c.RequestId)
                    .Select(r => new
                    {
                        r.RecipientRole,
                        r.SentCount,
                        r.LastSentAt,
                        r.IsAccepted
                    })
                    .ToListAsync();

                report.Add(new
                {
                    c.RequestId,
                    c.Status,
                    classDate = c.ClassDate?.ToString("yyyy-MM-dd"),
                    c.Time,
                    c.Day,
                    c.StudentId,
                    c.TutorId,
                    parsedClassStart = classStart,
                    inWindow,
                    skipReason,
                    reminderRows = reminders.Count,
                    reminders
                });
            }

            // ================================================
            // BACKGROUND SERVICE HEALTH
            // ================================================
            string hint;

            if (!_backgroundServiceRegistered)
            {
                hint = "ClassReminderService is NOT registered! " +
                       "Add this line in Program.cs (section 8. SERVICES): " +
                       "builder.Services.AddHostedService<ClassReminderService>(); " +
                       "then rebuild + restart the API. " +
                       "(Reminders still get created by the pending safety net.)";
            }
            else if (ClassReminderService.LastRunAt == null)
            {
                hint = "Service registered but has not run yet - " +
                       "restart the API and check the console for " +
                       "'Class Reminder Service started.'";
            }
            else if (ClassReminderService.LastError != null)
            {
                hint = "Service is running but its last cycle FAILED: " +
                       ClassReminderService.LastError;
            }
            else
            {
                hint = "Background service is running normally.";
            }

            return Ok(new
            {
                now,
                backgroundService = new
                {
                    registered = _backgroundServiceRegistered,
                    lastRunAt = ClassReminderService.LastRunAt,
                    lastError = ClassReminderService.LastError,
                    hint
                },
                classesInspected = report.Count,
                classes = report
            });
        }

        // ============================================================
        // DTOs
        // ============================================================
        public class AcceptReminderDto
        {
            public int RequestId { get; set; }
        }
    }
}
