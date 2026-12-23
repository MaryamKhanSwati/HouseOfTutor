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