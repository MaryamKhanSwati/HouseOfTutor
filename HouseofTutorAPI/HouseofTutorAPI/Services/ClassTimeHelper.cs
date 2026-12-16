using System.Globalization;
using System.Text.RegularExpressions;

namespace HouseofTutorAPI.Services
{
    // ============================================================
    // ClassTimeHelper
    //
    // Calculates the EXACT date + time a class starts.
    // This calculation lives in the BACKEND, it is never done
    // on the client.
    //
    // Supported Request.time formats (as stored in your DB):
    //   "10:00-11:00 am"
    //   "Fri, 10:00-11:00 am"          (day prefix, comma)
    //   "Fri,10:00-11:00 am"           (comma, no space)
    //   "Fri 10:00-11:00 am"           (day prefix, no comma)
    //   "Friday 10:00-11:00 am"
    //   "02:00-03:00 pm"
    //   "10:00 AM - 11:00 AM"
    //   "10:00 am-11:00 am" / "10:00AM-11:00AM"
    //   "10:00 – 11:00 am"             (en-dash)
    //   "10:00 to 11:00 am"
    //   "10.00-11.00 am"               (dot time separator)
    //   "14:00-15:00"                  (24-hour)
    //
    // Request.class_date is used when present (specific class).
    // Otherwise (weekly recurring class) the next occurrence of
    // Request.day is calculated ("Friday", "Fri", "fri", ...).
    // ============================================================
    public static class ClassTimeHelper
    {
        private static readonly string[] DayNames =
        {
            "sunday", "monday", "tuesday", "wednesday",
            "thursday", "friday", "saturday"
        };

        // Leading day tokens that may appear in Request.time
        // ("Fri, 10:00...", "Friday 10:00...", "F 10:00...").
        // Ordered longest-first so "friday" wins over "fri" over "f".
        private static readonly string[] DayPrefixes =
            new[]
            {
                "sunday", "monday", "tuesday", "wednesday",
                "thursday", "friday", "saturday",
                "thurs", "tues", "weds", "thur",
                "sun", "mon", "tue", "wed", "thu", "fri", "sat",
                "m", "t", "w", "r", "f", "s", "u"
            }
            .OrderByDescending(p => p.Length)
            .ToArray();

        // Single-letter schedule codes (MTWRFSU) used by some
        // timetables. Resolved deterministically so a value like
        // "T" never flips between Tuesday and Thursday.
        private static readonly Dictionary<string, DayOfWeek> SingleLetterDays =
            new(StringComparer.OrdinalIgnoreCase)
            {
                ["m"] = DayOfWeek.Monday,
                ["t"] = DayOfWeek.Tuesday,
                ["w"] = DayOfWeek.Wednesday,
                ["r"] = DayOfWeek.Thursday,
                ["f"] = DayOfWeek.Friday,
                ["s"] = DayOfWeek.Saturday,
                ["u"] = DayOfWeek.Sunday
            };

        /// <summary>
        /// Returns the exact class start DateTime (backend calculation).
        /// Returns false when the class date/time cannot be determined.
        /// </summary>
        public static bool TryGetClassStart(
            DateOnly? classDate,
            string? time,
            string? day,
            DateTime now,
            out DateTime classStart)
        {
            classStart = default;

            if (string.IsNullOrWhiteSpace(time))
                return false;

            if (!TryParseStartTime(time, out var startTime))
                return false;

            DateOnly date;

            if (classDate.HasValue)
            {
                // ========================================
                // Specific-date class
                // ========================================
                date = classDate.Value;
            }
            else
            {
                // ========================================
                // Weekly recurring class -> next occurrence
                // of Day that is still in the future
                // ========================================
                var next = NextDateOfDay(day, now, startTime);

                if (next == null)
                    return false;

                date = next.Value;
            }

            classStart = date.ToDateTime(startTime);
            return true;
        }

        // ============================================================
        // Parses the START time out of strings like
        //   "Fri, 10:00-11:00 am"
        // ============================================================
        public static bool TryParseStartTime(string raw, out TimeOnly startTime)
        {
            startTime = default;

            if (string.IsNullOrWhiteSpace(raw))
                return false;

            var t = raw.Trim();

            // --------------------------------------------
            // Normalize unicode dashes (en/em/minus) so
            // Split('-') always works: "10:00 – 11:00 am"
            // --------------------------------------------
            t = t.Replace('\u2013', '-')   // en dash
                 .Replace('\u2014', '-')   // em dash
                 .Replace('\u2212', '-');  // minus sign

            // --------------------------------------------
            // "10:00 a.m." / "10:00 a.m" -> "10:00 am"
            // --------------------------------------------
            t = Regex.Replace(
                t,
                @"([ap])\s*\.\s*m\s*\.?",
                "$1m",
                RegexOptions.IgnoreCase);

            // --------------------------------------------
            // "10:00 to 11:00 am" -> "10:00-11:00 am"
            // --------------------------------------------
            t = Regex.Replace(
                t,
                @"\s+(to|through|till)\s+",
                "-",
                RegexOptions.IgnoreCase);

            // --------------------------------------------
            // Drop a leading day prefix in ANY of these:
            //   "Fri, ..."  "Fri, ..." (no space)
            //   "Fri  ..."  "Friday ..."
            // --------------------------------------------
            t = StripDayPrefix(t);

            if (string.IsNullOrWhiteSpace(t))
                return false;

            // --------------------------------------------
            // Split "10:00-11:00 am" -> start / end
            // --------------------------------------------
            var range = t.Split('-', StringSplitOptions.TrimEntries);

            var startToken = range[0];

            // --------------------------------------------
            // Case 1: start token already has am/pm
            //         e.g. "10:00 AM"
            // --------------------------------------------
            if (HasMeridiem(startToken))
            {
                return TryParseTimeToken(startToken, out startTime);
            }

            if (!TryParseTimeToken(startToken, out var start))
                return false;

            // --------------------------------------------
            // Case 2: borrow the meridiem from the end
            //         token -> "10:00-11:00 am"
            // --------------------------------------------
            string? meridiem = null;

            if (range.Length > 1)
            {
                if (range[1].EndsWith("pm", StringComparison.OrdinalIgnoreCase))
                    meridiem = "PM";
                else if (range[1].EndsWith("am", StringComparison.OrdinalIgnoreCase))
                    meridiem = "AM";
            }

            if (meridiem != null)
            {
                if (meridiem == "PM" && start.Hour < 12)
                    start = start.AddHours(12);
                else if (meridiem == "AM" && start.Hour == 12)
                    start = new TimeOnly(0, start.Minute);

                // Fix ranges such as "11:00-12:00 pm"
                // (the start must be before the end)
                if (range.Length > 1 &&
                    TryParseTimeToken(range[1], out var end) &&
                    start >= end)
                {
                    start = start.Hour < 12
                        ? start.AddHours(12)    // "11:00-12:00 am" -> 11 PM
                        : start.AddHours(-12);  // "11:00-12:00 pm" -> 11 AM
                }
            }

            startTime = start;
            return true;
        }

        // ============================================================
        // Parses a single time token, tolerating:
        //   "10 : 00 am"   (spaces around the colon)
        //   "10.30 am"     (dot as time separator)
        // ============================================================
        private static bool TryParseTimeToken(string token, out TimeOnly result)
        {
            result = default;

            if (string.IsNullOrWhiteSpace(token))
                return false;

            token = Regex.Replace(token, @"\s*:\s*", ":").Trim();

            if (TimeOnly.TryParse(
                    token,
                    CultureInfo.InvariantCulture,
                    DateTimeStyles.None,
                    out result))
            {
                return true;
            }

            // "1 pm" / "2pm" -> "01:00 pm" / "02:00 pm"
            var shortAmPm = Regex.Match(
                token,
                @"^(\d{1,2})\s*(am|pm)$",
                RegexOptions.IgnoreCase);

            if (shortAmPm.Success &&
                int.TryParse(shortAmPm.Groups[1].Value, out var hh) &&
                hh >= 0 && hh <= 12)
            {
                var fixedToken =
                    $"{hh:00}:00 {shortAmPm.Groups[2].Value.ToLower()}";

                if (TimeOnly.TryParse(
                        fixedToken,
                        CultureInfo.InvariantCulture,
                        DateTimeStyles.None,
                        out result))
                {
                    return true;
                }
            }

            // "1" (bare hour, no minutes) -> "01:00"
            if (token.Length <= 2 &&
                int.TryParse(token, out var bareHour) &&
                bareHour >= 0 && bareHour <= 23)
            {
                if (TimeOnly.TryParse(
                        $"{bareHour:00}:00",
                        CultureInfo.InvariantCulture,
                        DateTimeStyles.None,
                        out result))
                {
                    return true;
                }
            }

            // "10.30" -> "10:30" (dot between digits only)
            if (token.Contains('.'))
            {
                var fixedToken = Regex.Replace(
                    token,
                    @"(?<=\d)\.(?=\d)",
                    ":");

                if (TimeOnly.TryParse(
                        fixedToken,
                        CultureInfo.InvariantCulture,
                        DateTimeStyles.None,
                        out result))
                {
                    return true;
                }
            }

            result = default;
            return false;
        }

        // ============================================================
        // Removes a leading day name from the time string:
        //   "Fri, 10:00-11:00 am"    -> "10:00-11:00 am"
        //   "Fri,10:00-11:00 am"     -> "10:00-11:00 am"
        //   "Fri 10:00-11:00 am"     -> "10:00-11:00 am"
        //   "Friday 10:00-11:00 am"  -> "10:00-11:00 am"
        //   "10:00-11:00 am"         -> unchanged
        // ============================================================
        private static string StripDayPrefix(string t)
        {
            foreach (var prefix in DayPrefixes)
            {
                if (t.Length < prefix.Length ||
                    !t.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                // the day token must END here (next char is not a letter)
                if (t.Length > prefix.Length && char.IsLetter(t[prefix.Length]))
                    continue;

                t = t.Substring(prefix.Length);
                break;
            }

            // trim leftover separators: ", 10:00..." / ". 10:00..."
            return t.TrimStart(' ', '\t', ',', '.');
        }

        // ============================================================
        // Next future occurrence of the given day name
        // ("Friday", "Fri", "fri", "F", ...)
        // ============================================================
        private static DateOnly? NextDateOfDay(
            string? day,
            DateTime after,
            TimeOnly startTime)
        {
            if (string.IsNullOrWhiteSpace(day))
                return null;

            var wanted = day.Trim();

            for (int i = 0; i < 8; i++)
            {
                // DateOnly, NOT DateTime: after.Date would give a
                // DateTime which has no ToDateTime() method
                var candidate = DateOnly.FromDateTime(after).AddDays(i);

                if (!DayMatches(wanted, candidate.DayOfWeek))
                    continue;

                // the occurrence must still be in the future
                if (candidate.ToDateTime(startTime) > after)
                    return candidate;
            }

            return null;
        }

        // ============================================================
        // Exact, unambiguous day matching:
        //   "Friday" / "friday"  -> exact
        //   "Fri" / "fri" / "tues" / "thur" -> unique abbreviation
        //   "T" / "S" -> deterministic MTWRFSU single-letter code
        // ============================================================
        private static bool DayMatches(string wanted, DayOfWeek dow)
        {
            wanted = wanted.Trim().Trim('.', ',').ToLowerInvariant();

            if (wanted.Length == 0)
                return false;

            var full = DayNames[(int)dow];

            // exact full name
            if (wanted == full)
                return true;

            // single-letter schedule codes
            if (wanted.Length == 1)
            {
                return SingleLetterDays.TryGetValue(wanted, out var mapped) &&
                       mapped == dow;
            }

            // abbreviation ("fri" -> friday) or plural ("fridays")
            if (full.StartsWith(wanted, StringComparison.Ordinal))
                return true;

            if (wanted.StartsWith(full, StringComparison.Ordinal))
                return true;

            return false;
        }

        private static bool HasMeridiem(string token) =>
            token.EndsWith("am", StringComparison.OrdinalIgnoreCase) ||
            token.EndsWith("pm", StringComparison.OrdinalIgnoreCase);
    }
}
