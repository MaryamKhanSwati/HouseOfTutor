using HouseofTutorAPI.Models;

namespace HouseofTutorAPI.Services;

/// <summary>
/// Single source of truth for the Visiting / Non-Visiting fee-range rules.
///
/// Background (inspected 2026-12-21):
///   * <c>Course.admin_set_min/max_hourly_rate</c> was the ONLY admin range.
///     It is KEPT untouched as the legacy/common range.
///   * <c>Tutor.teaching_mode</c> already stores exactly "Visiting" or
///     "Non-Visiting" (normalised in AuthController; VARCHAR(20), no change).
///   * <c>Tutor_Course_Rate.hourly_rate</c> is the tutor's ACTUAL selected fee
///     shown to students. Its meaning does not change.
///   * This extension adds four nullable columns to Course (and a snapshot
///     of them to Tutor_Course_Rate):
///       visiting_admin_set_min/max_hourly_rate,
///       non_visiting_admin_set_min/max_hourly_rate.
///     Resolution always prefers the tutor-type pair and falls back to the
///     legacy pair, so subjects/tutors created before the migration keep
///     working with the exact same validation as before.
/// </summary>
public static class FeeRangeHelper
{
    public const string Visiting = "Visiting";
    public const string NonVisiting = "Non-Visiting";

    public static bool IsVisiting(string? teachingMode) =>
        string.Equals(teachingMode?.Trim(), Visiting, StringComparison.OrdinalIgnoreCase);

    public static bool IsNonVisiting(string? teachingMode) =>
        string.Equals(teachingMode?.Trim(), NonVisiting, StringComparison.OrdinalIgnoreCase);

    /// <summary>Canonical label for messages; unknown/null mode => legacy label.</summary>
    public static string Label(string? teachingMode) =>
        IsVisiting(teachingMode) ? Visiting :
        IsNonVisiting(teachingMode) ? NonVisiting : "Tutor";

    private static bool HasPair(decimal? min, decimal? max) => min.HasValue && max.HasValue;

    private static bool IsCompletePair(decimal? min, decimal? max, out decimal lo, out decimal hi)
    {
        lo = min ?? 0;
        hi = max ?? 0;
        return min.HasValue && max.HasValue;
    }

    /// <summary>Effective Visiting range of a course (type pair, else legacy pair).</summary>
    public static (decimal Min, decimal Max)? EffectiveVisitingRange(Course course)
    {
        if (IsCompletePair(course.VisitingAdminSetMinHourlyRate,
                           course.VisitingAdminSetMaxHourlyRate, out var lo, out var hi))
            return (lo, hi);

        if (IsCompletePair(course.AdminSetMinHourlyRate,
                           course.AdminSetMaxHourlyRate, out lo, out hi))
            return (lo, hi);

        return null;
    }

    /// <summary>Effective Non-Visiting range of a course (type pair, else legacy pair).</summary>
    public static (decimal Min, decimal Max)? EffectiveNonVisitingRange(Course course)
    {
        if (IsCompletePair(course.NonVisitingAdminSetMinHourlyRate,
                           course.NonVisitingAdminSetMaxHourlyRate, out var lo, out var hi))
            return (lo, hi);

        if (IsCompletePair(course.AdminSetMinHourlyRate,
                           course.AdminSetMaxHourlyRate, out lo, out hi))
            return (lo, hi);

        return null;
    }

    /// <summary>
    /// The range a given tutor may price in: Visiting pair for Visiting
    /// tutors, Non-Visiting pair for Non-Visiting tutors, legacy pair as
    /// fallback (including when TeachingMode is NULL/unknown on old rows —
    /// same behaviour as before this extension).
    /// </summary>
    public static (decimal Min, decimal Max)? ResolveApplicableRange(
        Course course, string? teachingMode)
    {
        if (IsVisiting(teachingMode))
            return EffectiveVisitingRange(course);

        if (IsNonVisiting(teachingMode))
            return EffectiveNonVisitingRange(course);

        // Unknown / not-yet-set TeachingMode: legacy behaviour.
        if (IsCompletePair(course.AdminSetMinHourlyRate,
                           course.AdminSetMaxHourlyRate, out var lo, out var hi))
            return (lo, hi);

        return EffectiveVisitingRange(course) ?? EffectiveNonVisitingRange(course);
    }

    /// <summary>
    /// Validates one or more admin fee-range pairs.
    /// Returns null when valid, otherwise a user-facing error message
    /// (matching the existing controllers' { message = ... } style).
    ///
    /// Rules:
    ///   1. A pair is either fully present or fully absent.
    ///   2. Present pairs must be &gt; 0 and min &lt;= max.
    ///   3. When BOTH the Visiting and Non-Visiting pairs are present(merged)
    ///      values), Visiting must be the HIGHER range:
    ///        visitingMin &gt;= nonVisitingMin AND visitingMax &gt;= nonVisitingMax
    ///        AND at least one of the two bounds strictly greater.
    ///      (Equality of both bounds is the pre-migration backfill state;
    ///       it is rejected only when an admin actively submits rates, which
    ///       forces the admin to differentiate the ranges in the new UI.)
    /// </summary>
    public static string? ValidateFeeRanges(
        decimal? legacyMin, decimal? legacyMax,
        decimal? visitingMin, decimal? visitingMax,
        decimal? nonVisitingMin, decimal? nonVisitingMax)
    {
        var error = ValidatePair(legacyMin, legacyMax,
            "Both legacy minimum and maximum rates must be provided together.");
        if (error != null) return error;

        error = ValidatePair(visitingMin, visitingMax,
            "Both Visiting minimum and maximum rates must be provided together.");
        if (error != null) return error;

        error = ValidatePair(nonVisitingMin, nonVisitingMax,
            "Both Non-Visiting minimum and maximum rates must be provided together.");
        if (error != null) return error;

        if (HasPair(visitingMin, visitingMax) && HasPair(nonVisitingMin, nonVisitingMax))
        {
            if (visitingMin!.Value < nonVisitingMin!.Value ||
                visitingMax!.Value < nonVisitingMax!.Value)
            {
                return "Visiting tutor fee range must be higher than the Non-Visiting tutor fee range.";
            }

            if (visitingMin.Value == nonVisitingMin.Value &&
                visitingMax.Value == nonVisitingMax.Value)
            {
                return "Visiting tutor fee range must be higher than the Non-Visiting tutor fee range.";
            }
        }

        return null;
    }

    private static string? ValidatePair(decimal? min, decimal? max, string pairMessage)
    {
        if (min.HasValue != max.HasValue)
            return pairMessage;

        if (!min.HasValue)
            return null;

        if (min.Value < 0 || max!.Value < 0)
            return "Rates cannot be negative.";

        if (min.Value <= 0 || max.Value <= 0)
            return "Rates must be greater than zero.";

        if (min.Value > max.Value)
            return "Minimum rate cannot be greater than maximum rate.";

        return null;
    }

    /// <summary>
    /// Writes the applicable-range snapshot onto a TutorCourseRate row,
    /// exactly as AddTutorCourses already did with the legacy columns,
    /// plus the Visiting / Non-Visiting snapshot columns.
    /// </summary>
    public static void ApplySnapshot(
        TutorCourseRate rate,
        Course course,
        (decimal Min, decimal Max) applicable)
    {
        rate.AdminSetMinHourlyRate = applicable.Min;
        rate.AdminSetMaxHourlyRate = applicable.Max;

        var visiting = EffectiveVisitingRange(course);
        var nonVisiting = EffectiveNonVisitingRange(course);

        rate.VisitingAdminSetMinHourlyRate = visiting?.Min;
        rate.VisitingAdminSetMaxHourlyRate = visiting?.Max;
        rate.NonVisitingAdminSetMinHourlyRate = nonVisiting?.Min;
        rate.NonVisitingAdminSetMaxHourlyRate = nonVisiting?.Max;
    }

    /// <summary>
    /// For the Admin "set rate by ..." bulk endpoints: snapshot a per-tutor
    /// override into the legacy columns (unchanged behaviour) AND into the
    /// column matching that tutor's TeachingMode.
    /// </summary>
    public static void ApplyPerTutorSnapshot(
        TutorCourseRate rate, string? teachingMode, decimal min, decimal max)
    {
        rate.AdminSetMinHourlyRate = min;
        rate.AdminSetMaxHourlyRate = max;

        if (IsVisiting(teachingMode))
        {
            rate.VisitingAdminSetMinHourlyRate = min;
            rate.VisitingAdminSetMaxHourlyRate = max;
        }
        else if (IsNonVisiting(teachingMode))
        {
            rate.NonVisitingAdminSetMinHourlyRate = min;
            rate.NonVisitingAdminSetMaxHourlyRate = max;
        }
    }
}
