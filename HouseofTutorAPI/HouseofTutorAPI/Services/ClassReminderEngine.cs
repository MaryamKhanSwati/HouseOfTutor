using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services
{
    // ============================================================
    // CLASS REMINDER ENGINE  (shared core)
    //
    // The SAME logic is used by:
    //   1. ClassReminderService  — background, every 30 seconds
    //   2. ReminderController.Pending — safety net: when the app
    //      polls GET /api/Reminder/pending, due reminders are
    //      created right there (throttled to once per 15 s).
    //
    // So rows in dbo.Class_Reminder are created even if the
    // hosted service was never registered in Program.cs.
    //
    // Rules:
    //   - class must be Accepted with tutor + student
    //   - window: classStart - 15 min <= now < classStart
    //   - no row yet          -> create (first send)
    //   - row, not accepted   -> re-send (sent_count++)
    //   - row, accepted       -> NEVER touch again
    // ============================================================
    public static class ClassReminderEngine
    {
        // Remind exactly 15 minutes before the class
        public const int LeadMinutes = 15;

        // An UNACCEPTED reminder is re-sent every 2 minutes
        public const int ResendSeconds = 120;

        // -----------------------------------------------------
        // THROTTLE for the controller safety net
        // -----------------------------------------------------
        private static readonly object _throttleLock = new();
        private static DateTime _lastRun = DateTime.MinValue;

        public static bool TryThrottle(TimeSpan minInterval)
        {
            lock (_throttleLock)
            {
                if (DateTime.Now - _lastRun < minInterval)
                    return false;

                _lastRun = DateTime.Now;
                return true;
            }
        }

        // ============================================================
        // CREATE / RE-SEND every reminder that is DUE right now.
        // Returns how many reminders were (re)sent.
        // ============================================================
        public static async Task<int> EnsureDueRemindersAsync(
            HouseofTutorDbContext db,
            DateTime now,
            ILogger? logger = null,
            CancellationToken cancellationToken = default)
        {
            int sent = 0;

            // ================================================
            // All confirmed classes that have both parties
            // ================================================
            var classes = await db.Requests
                .Where(r =>
                    r.Status == "Accepted" &&
                    r.StudentId != null &&
                    r.TutorId != null)
                .Select(r => new
                {
                    r.RequestId,
                    r.ClassDate,
                    r.Time,
                    r.Day,
                    r.StudentId,
                    r.TutorId
                })
                .ToListAsync(cancellationToken);

            foreach (var cls in classes)
            {
                // ========================================
                // BACKEND CALCULATION of the class start
                // ========================================
                if (!ClassTimeHelper.TryGetClassStart(
                        cls.ClassDate,
                        cls.Time,
                        cls.Day,
                        now,
                        out var classStart))
                {
                    continue; // cannot determine time -> skip
                }

                // ========================================
                // 15-MINUTE WINDOW (calculated in backend)
                //   classStart - 15min <= now < classStart
                // ========================================
                var windowStart = classStart.AddMinutes(-LeadMinutes);

                if (now < windowStart || now >= classStart)
                    continue;

                // ========================================
                // Existing reminder rows of this class
                // ========================================
                var reminders = await db.ClassReminders
                    .Where(r => r.RequestId == cls.RequestId)
                    .ToListAsync(cancellationToken);

                // ========================================
                // The two recipients: Tutor + Student
                // ========================================
                var recipients = new[]
                {
                    new { Role = "Tutor",   TutorId = cls.TutorId, StudentId = (int?)null },
                    new { Role = "Student", TutorId = (int?)null,  StudentId = cls.StudentId }
                };

                foreach (var recipient in recipients)
                {
                    var reminder = reminders
                        .FirstOrDefault(r => r.RecipientRole == recipient.Role);

                    // ----------------------------------------
                    // ALREADY ACCEPTED -> NEVER SEND AGAIN
                    // ----------------------------------------
                    if (reminder != null && reminder.IsAccepted)
                        continue;

                    // ----------------------------------------
                    // RESEND THROTTLE (every 2 minutes)
                    // ----------------------------------------
                    if (reminder != null &&
                        reminder.LastSentAt.HasValue &&
                        (now - reminder.LastSentAt.Value).TotalSeconds < ResendSeconds)
                    {
                        continue;
                    }

                    bool isFirstSend = reminder == null;

                    if (reminder == null)
                    {
                        reminder = new ClassReminder
                        {
                            RequestId = cls.RequestId,
                            RecipientRole = recipient.Role,
                            TutorId = recipient.TutorId,
                            StudentId = recipient.StudentId,
                            SentCount = 0,
                            IsAccepted = false,
                            CreatedDate = now
                        };

                        db.ClassReminders.Add(reminder);
                        reminders.Add(reminder);
                    }

                    // ----------------------------------------
                    // SEND / RE-SEND
                    // ----------------------------------------
                    reminder.SentCount++;
                    reminder.LastSentAt = now;
                    sent++;

                    // ----------------------------------------
                    // HOOK: put your real delivery here
                    // (FCM push / email / SMS)
                    // ----------------------------------------

                    logger?.LogInformation(
                        "{Action} class reminder: request {RequestId}, {Role} " +
                        "(tutor {TutorId} / student {StudentId}), " +
                        "class starts {ClassStart:yyyy-MM-dd HH:mm}, send #{SentCount}.",
                        isFirstSend ? "SEND" : "RE-SEND",
                        cls.RequestId,
                        recipient.Role,
                        recipient.TutorId,
                        recipient.StudentId,
                        classStart,
                        reminder.SentCount);
                }

                await db.SaveChangesAsync(cancellationToken);
            }

            return sent;
        }
    }
}
