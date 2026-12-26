using System.Globalization;
using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>Time-clash and LT room checks shared by attendance and make-up classes.</summary>
public static class Scheduling
{
    /// <summary>Existing data stores days as "Mon" or "Monday".</summary>
    public static bool SameDay(string? day, DateOnly date) =>
        day != null && day.Trim().StartsWith(date.DayOfWeek.ToString()[..3], StringComparison.OrdinalIgnoreCase);

    /// <summary>
    /// True when the tutor already has a group class or make-up class that
    /// overlaps the given slot. Used to stop double-booking a tutor.
    /// </summary>
    public static async Task<string?> ClassClash(this HouseofTutorContext db, int tutorId, DateOnly date,
        TimeOnly start, TimeOnly end, int? ignoreGroupClassId = null)
    {
        if (await db.GroupClasses.AnyAsync(c => c.TutorId == tutorId && c.ClassDate == date
                && c.Status != "Cancelled" && c.GroupClassId != ignoreGroupClassId
                && c.StartTime < end && start < c.EndTime))
            return "You already have a group class at this date and time.";

        if (await db.MakeupClasses.AnyAsync(m => m.TutorId == tutorId && m.ClassDate == date
                && m.Status != "Cancelled" && m.StartTime < end && start < m.EndTime))
            return "You already have a make-up class at this date and time.";

        return null;
    }

    /// <summary>Clash with an accepted class of the tutor or the student (own, or of a group they are in).</summary>
    public static async Task<string?> OneToOneClash(this HouseofTutorContext db, int tutorId, int studentId,
        DateOnly date, TimeOnly start, TimeOnly end)
    {
        var groups = db.StudyGroups.Where(g => g.Status != "Cancelled" && g.Status != "Completed"
            && g.StudyGroupMembers.Any(m => m.StudentId == studentId && m.Status == "Active"));
        var classes = await db.Requests.AsNoTracking()
            .Where(r => r.ClassDate == date && r.Status == "Accepted" && r.LeaveStatus != "Approved"
                        && (r.TutorId == tutorId || r.StudentId == studentId
                            || groups.Any(g => r.StudyGroupId == g.StudyGroupId
                                || (r.StudentId == g.CreatedByStudentId && r.TutorId == g.TutorId && r.CourseId == g.CourseId))))
            .Select(r => new { r.TutorId, r.Time }).ToListAsync();
        var clash = classes.Where(c => Overlaps(c.Time ?? "", start, end)).ToList();
        if (clash.Count == 0) return null;
        return clash.Any(c => c.TutorId == tutorId)
            ? "You already have a class at this date and time."
            : "The student already has a class at this date and time.";
    }

    /// <summary>True when one of the students already has a scheduled make-up class that overlaps.</summary>
    public static Task<bool> StudentMakeupClash(this HouseofTutorContext db, ICollection<int> studentIds,
        DateOnly date, TimeOnly start, TimeOnly end) =>
        db.MakeupClassStudents.AnyAsync(s => studentIds.Contains(s.StudentId) && s.InvitationStatus != "Rejected"
            && s.MakeupClass.Status == "Scheduled" && s.MakeupClass.ClassDate == date
            && s.MakeupClass.StartTime < end && start < s.MakeupClass.EndTime);

    public sealed record FreeSlot(DateOnly ClassDate, TimeOnly StartTime, TimeOnly EndTime);

    /// <summary>
    /// Times in the next 30 days when the tutor and every student are available in their
    /// weekly schedules and nobody has a class. Earliest first.
    /// </summary>
    public static async Task<List<FreeSlot>> FreeMakeupSlots(this HouseofTutorContext db, int tutorId,
        List<int> studentIds, int limit = 20)
    {
        var tutorTimes = await db.Schedules.AsNoTracking().Where(s => s.TutorId == tutorId).ToListAsync();
        var studentTimes = await db.StudentSchedules.AsNoTracking()
            .Where(s => s.StudentId != null && studentIds.Contains(s.StudentId.Value)).ToListAsync();
        var now = PakistanTime.Now();
        var today = DateOnly.FromDateTime(now);
        var free = new List<FreeSlot>();

        for (var date = today; date <= today.AddDays(30); date = date.AddDays(1))
        {
            bool OnDate(string? day, DateOnly? from, DateOnly? to) =>
                SameDay(day, date) && (from == null || from <= date) && (to == null || to >= date);

            var students = studentTimes.Where(s => OnDate(s.Day, s.StartDate, s.EndDate)).ToList();
            var slots = tutorTimes.Where(s => OnDate(s.Day, s.StartDate, s.EndDate))
                .Select(s => TryRange(s.Time, out var from, out var to) ? new FreeSlot(date, from, to) : null)
                .OfType<FreeSlot>().Distinct().OrderBy(s => s.StartTime).ThenBy(s => s.EndTime);

            foreach (var slot in slots)
            {
                if (date.ToDateTime(slot.StartTime) <= now) continue;
                if (!studentIds.All(id => students.Any(s => s.StudentId == id
                        && TryRange(s.Time, out var from, out var to)
                        && from <= slot.StartTime && slot.EndTime <= to))) continue;
                if (await db.ClassClash(tutorId, date, slot.StartTime, slot.EndTime) != null
                    || await db.StudentMakeupClash(studentIds, date, slot.StartTime, slot.EndTime)) continue;

                bool busy = false;
                foreach (var id in studentIds)
                    busy = busy || await db.OneToOneClash(tutorId, id, date, slot.StartTime, slot.EndTime) != null;
                if (busy) continue;

                free.Add(slot);
                if (free.Count == limit) return free;
            }
        }
        return free;
    }

    /// <summary>
    /// LT_Room.capacity is the number of bookings a room can hold at once, matching how
    /// tutor search already counts LT_Room_Booking.
    /// </summary>
    public static async Task<string?> RoomProblem(this HouseofTutorContext db, LtRoom room, DateOnly date,
        TimeOnly start, TimeOnly end)
    {
        if (room.Status != "Active") return $"{room.RoomName} is not active.";

        var blocked = await db.LtRoomSchedules
            .Where(s => s.LtRoomId == room.LtRoomId && s.Status == "Unavailable").ToListAsync();
        if (blocked.Any(s => SameDay(s.Day, date)
                && (s.StartDate == null || s.StartDate <= date)
                && (s.EndDate == null || s.EndDate >= date)
                && Overlaps(s.Time, start, end)))
            return $"{room.RoomName} is marked unavailable at this time.";

        var bookings = await db.LtRoomBookings
            .Where(b => b.LtRoomId == room.LtRoomId && b.Status == "Booked"
                            && (b.ClassDate == null || b.ClassDate == date)
                            && b.StartTime < end && start < b.EndTime)
            .ToListAsync();
        int used = bookings.Count(b => b.ClassDate == date || SameDay(b.Day, date));
        return used >= Math.Max(room.Capacity, 1) ? $"{room.RoomName} is fully booked at this time." : null;
    }

    /// <summary>A weekly booking (no class date) that holds the room for an accepted request.</summary>
    public static LtRoomBooking NewRecurringLtRoomBooking(LtRoom room, int tutorId, int courseId, int? studentId,
        int? studyGroupId, string day, TimeOnly start, TimeOnly end) => new()
        {
            LtRoomId = room.LtRoomId,
            TutorId = tutorId,
            CourseId = courseId,
            StudentId = studentId,
            StudyGroupId = studyGroupId,
            Day = day,
            StartTime = start,
            EndTime = end,
            ClassDate = null,
            Status = "Booked",
            CreatedDate = PakistanTime.Now()
        };

    /// <summary>
    /// First active room that is open for this weekly slot and still has a free place.
    /// Uses the same rules as the Non-Visiting tutor search, so an offered slot can be booked.
    /// </summary>
    public static async Task<LtRoom?> FindAvailableLtRoom(this HouseofTutorContext db, string day,
        TimeOnly start, TimeOnly end)
    {
        var rooms = await db.LtRooms.Where(r => r.Status == "Active").OrderBy(r => r.LtRoomId).ToListAsync();
        var schedules = await db.LtRoomSchedules.AsNoTracking().Where(s => s.Status == "Available").ToListAsync();
        var bookings = await db.LtRoomBookings.AsNoTracking()
            .Where(b => b.Status == "Booked" && b.StartTime < end && start < b.EndTime).ToListAsync();
        // Rooms already given to earlier slots of the same request are not saved yet.
        bookings.AddRange(db.LtRoomBookings.Local.Where(b =>
            b.LtBookingId <= 0 && b.Status == "Booked" && b.StartTime < end && start < b.EndTime));

        return rooms.FirstOrDefault(room =>
            schedules.Any(s => s.LtRoomId == room.LtRoomId && SameDay(s.Day, day)
                && TryRange(s.Time, out var from, out var to) && from <= start && end <= to)
            && bookings.Count(b => b.LtRoomId == room.LtRoomId && SameDay(b.Day, day))
                < (room.Capacity > 0 ? room.Capacity : 3));
    }

    /// <summary>True when this student (or group) already holds a room for the weekly slot.</summary>
    public static async Task<bool> HasRecurringLtRoomBooking(this HouseofTutorContext db, int tutorId, int courseId,
        int? studentId, int? studyGroupId, string day, TimeOnly start, TimeOnly end) =>
        (await db.LtRoomBookings.AsNoTracking()
            .Where(b => b.TutorId == tutorId && b.CourseId == courseId && b.StudentId == studentId
                        && b.StudyGroupId == studyGroupId && b.ClassDate == null && b.Status == "Booked"
                        && b.StartTime == start && b.EndTime == end)
            .Select(b => b.Day).ToListAsync())
        .Any(d => SameDay(d, day));

    /// <summary>
    /// Frees the weekly rooms of a course: one student's, or everyone's when no student is given.
    /// Dated make-up bookings are left alone. The caller saves the changes.
    /// </summary>
    public static async Task ReleaseLtRoomBookings(this HouseofTutorContext db, int tutorId, int courseId,
        int? studentId, string status)
    {
        var bookings = await db.LtRoomBookings
            .Where(b => b.TutorId == tutorId && b.CourseId == courseId && b.ClassDate == null
                        && b.Status == "Booked" && (studentId == null || b.StudentId == studentId))
            .ToListAsync();
        bookings.ForEach(b => b.Status = status);
    }

    private static bool SameDay(string? a, string? b)
    {
        a = a?.Trim();
        b = b?.Trim();
        return a?.Length >= 3 && b?.Length >= 3 && a[..3].Equals(b[..3], StringComparison.OrdinalIgnoreCase);
    }

    // Room schedule and request times are free text such as "9:00-10:00 am" or "11:00-12:00 pm".
    private static bool Overlaps(string range, TimeOnly start, TimeOnly end) =>
        !TryRange(range, out var from, out var to) || (from < end && start < to);

    /// <summary>Parses "10:00-11:00 am" (and the other stored formats) into a time range.</summary>
    public static bool TryRange(string? range, out TimeOnly from, out TimeOnly to)
    {
        from = to = default;
        var parts = (range ?? "").ToLowerInvariant().Replace(" ", "").Replace("–", "-").Split('-');
        if (parts.Length != 2) return false;

        var suffix = parts[1].EndsWith("pm") ? "pm" : parts[1].EndsWith("am") ? "am" : "";
        if (!TryTime(parts[1], out to)) return false;
        var first = parts[0].EndsWith("m") ? parts[0] : parts[0] + suffix;
        if (!TryTime(first, out from)) return false;
        // "11:00-12:00 pm" starts in the morning.
        if (from >= to && from.Hour >= 12) from = from.AddHours(-12);
        return from < to;
    }

    private static bool TryTime(string value, out TimeOnly time) =>
        TimeOnly.TryParseExact(value, new[] { "h:mmtt", "htt", "H:mm" },
            CultureInfo.InvariantCulture, DateTimeStyles.None, out time);
}