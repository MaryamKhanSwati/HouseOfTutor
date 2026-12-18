using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>Creates persistent in-app reminders only; no device/OS notification delivery.</summary>
public sealed class UpcomingClassNotificationService : BackgroundService
{
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ILogger<UpcomingClassNotificationService> _logger;
    private readonly IConfiguration _configuration;
    public UpcomingClassNotificationService(IServiceScopeFactory scopeFactory, ILogger<UpcomingClassNotificationService> logger, IConfiguration configuration)
    { _scopeFactory = scopeFactory; _logger = logger; _configuration = configuration; }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var interval = Math.Clamp(_configuration.GetValue("Notifications:ReminderPollSeconds", 30), 15, 300);
        var leadMinutes = Math.Clamp(_configuration.GetValue("Notifications:ReminderLeadMinutes", 15), 1, 1440);
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                using var scope = _scopeFactory.CreateScope();
                var db = scope.ServiceProvider.GetRequiredService<HouseofTutorDbContext>();
                var notifications = scope.ServiceProvider.GetRequiredService<NotificationService>();
                var now = DateTime.Now;
                // Only accepted, concrete class/request rows with both participants are eligible.
                var classes = await db.Requests.AsNoTracking().Where(r => r.Status == "Accepted" && r.StudentId != null && r.TutorId != null)
                    .Select(r => new { r.RequestId, r.StudentId, r.TutorId, r.ClassDate, r.Day, r.Time }).ToListAsync(stoppingToken);
                foreach (var cls in classes)
                {
                    if (!ClassTimeHelper.TryGetClassStart(cls.ClassDate, cls.Time, cls.Day, now, out var start)) continue;
                    if (start <= now || start > now.AddMinutes(leadMinutes)) continue;
                    var targets = await (from student in db.Students.AsNoTracking()
                                         join tutor in db.Tutors.AsNoTracking() on cls.TutorId equals tutor.TutorId
                                         where student.StudentId == cls.StudentId
                                         select new { StudentUserId = student.UserId, TutorUserId = tutor.UserId }).FirstOrDefaultAsync(stoppingToken);
                    if (targets == null) continue;
                    var text = $"Your class starts at {start:hh:mm tt} on {start:dd MMM yyyy}.";
                    if (targets.StudentUserId is int studentUser)
                        await notifications.CreateAsync(studentUser, "UpcomingClassReminder", "Upcoming class", text,
                            $"class:reminder:{cls.RequestId}:{studentUser}", requestId: cls.RequestId, classId: cls.RequestId,
                            actionRoute: "StudentAllClasses", actionId: cls.RequestId, ct: stoppingToken);
                    if (targets.TutorUserId is int tutorUser)
                        await notifications.CreateAsync(tutorUser, "UpcomingClassReminder", "Upcoming class", text,
                            $"class:reminder:{cls.RequestId}:{tutorUser}", requestId: cls.RequestId, classId: cls.RequestId,
                            actionRoute: "TutorAllClasses", actionId: cls.RequestId, ct: stoppingToken);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
            catch (Exception ex) { _logger.LogError(ex, "Error creating upcoming class notifications."); }
            try { await Task.Delay(TimeSpan.FromSeconds(interval), stoppingToken); }
            catch (OperationCanceledException) { break; }
        }
    }
}