using System;

namespace HouseofTutorAPI.Services;

/// <summary>
/// The app's business day is Pakistan's. Attendance "today", class dates and
/// make-up scheduling all use this instead of the server's local clock.
/// </summary>
public static class PakistanTime
{
    private static readonly TimeZoneInfo Zone = ResolveZone();

    private static TimeZoneInfo ResolveZone()
    {
        try { return TimeZoneInfo.FindSystemTimeZoneById("Pakistan Standard Time"); }
        catch (TimeZoneNotFoundException) { return TimeZoneInfo.FindSystemTimeZoneById("Asia/Karachi"); }
        catch (InvalidTimeZoneException) { return TimeZoneInfo.FindSystemTimeZoneById("Asia/Karachi"); }
    }

    public static DateTime Now() => TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, Zone);

    public static DateOnly Today() => DateOnly.FromDateTime(Now());
}