using HouseofTutorAPI.Models;

namespace HouseofTutorAPI.Services;

// ============================================================================
// EXTENDED TEACHING RADIUS POLICY (single source of truth)
//
// Shared, stateless helper used by the EXISTING controllers/services so the
// radius rules and the fee multiplier are NEVER duplicated:
//
//   * StudentController.SearchTutorByTimeAndLocation  (search + displayed fee)
//   * StudentController.CompareTutors / GetTutorProfile / CreateRequest
//   * TutorController.MarkCourseDone                   (actual charged fee)
//   * CourseLeaveService.LeaveAsync                   (settlement fee)
//
// Rules (Visiting tutors only):
//   distance <= normal radius                    -> NORMAL fee  (x1)
//   normal radius < distance <= extended radius  -> DOUBLE fee  (x2)
//   distance > extended radius                   -> tutor not shown / not charged
//
// The distance is the straight-line (Haversine) distance in KM, computed from
// the tutor's and student's STORED coordinates - the exact same formula the
// existing visiting-tutor search already used for its radius filter. The
// frontend never sends a fee: every fee is calculated here, server-side.
// ============================================================================

public enum RadiusMatchType
{
    /// <summary>Distance unknown (missing coordinates) - treated exactly
    /// like the existing behaviour: normal radius terms apply.</summary>
    UnknownLocation = 0,

    /// <summary>Student is within the tutor's normal radius - normal fee.</summary>
    WithinNormalRadius = 1,

    /// <summary>Student is outside the normal radius but within the agreed
    /// extended radius - double fee.</summary>
    WithinExtendedRadius = 2,

    /// <summary>Student is beyond every radius the tutor serves.</summary>
    OutsideAllRadii = 3
}

public static class ExtendedRadiusPolicy
{
    /// <summary>Fee multiplier applied outside the normal radius but within
    /// the extended radius.</summary>
    public const decimal ExtendedRadiusFeeMultiplier = 2m;

    /// <summary>Label shown for extended-radius (urgent) search results.</summary>
    public const string UrgentMatchLabel = "Urgent Tutor / Double Fee";

    /// <summary>Sanity cap for radius values accepted from clients (KM).</summary>
    public const double MaxAllowedRadiusKm = 500;

    /// <summary>
    /// Haversine straight-line distance in KM. Same formula (R = 6371 KM)
    /// that StudentController.CalculateDistance already uses - kept identical
    /// so existing radius filtering behaviour does not change.
    /// </summary>
    public static double CalculateDistanceKm(
        double lat1, double lon1, double lat2, double lon2)
    {
        const double R = 6371;

        double dLat = DegreesToRadians(lat2 - lat1);
        double dLon = DegreesToRadians(lon2 - lon1);

        double a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                   Math.Cos(DegreesToRadians(lat1)) *
                   Math.Cos(DegreesToRadians(lat2)) *
                   Math.Sin(dLon / 2) * Math.Sin(dLon / 2);

        double c = 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));

        return R * c;
    }

    private static double DegreesToRadians(double degrees)
    {
        return degrees * (Math.PI / 180);
    }

    /// <summary>
    /// True when this tutor can serve students through the extended radius:
    /// Visiting mode, opt-in enabled, a valid normal radius and an extended
    /// radius that is greater than the normal radius.
    /// </summary>
    public static bool IsExtendedRadiusEligible(
        string? teachingMode,
        bool teachOutsideRadius,
        int? normalRadius,
        double? maximumExtendedRadius)
    {
        return string.Equals(teachingMode, "Visiting", StringComparison.OrdinalIgnoreCase)
            && teachOutsideRadius
            && normalRadius.HasValue
            && normalRadius.Value > 0
            && maximumExtendedRadius.HasValue
            && maximumExtendedRadius.Value > normalRadius.Value;
    }

    public static bool IsExtendedRadiusEligible(Tutor tutor)
    {
        return IsExtendedRadiusEligible(
            tutor.TeachingMode,
            tutor.TeachOutsideRadius,
            tutor.Radius,
            tutor.MaximumExtendedRadius);
    }

    /// <summary>
    /// Classifies the student's location against the tutor's radii.
    /// straightLineKm is null when either side has no valid coordinates -
    /// callers keep the existing "location unavailable" behaviour for that
    /// case (UnknownLocation is never charged double).
    /// </summary>
    public static RadiusMatchType EvaluateMatch(
        string? teachingMode,
        bool teachOutsideRadius,
        int? normalRadius,
        double? maximumExtendedRadius,
        double? straightLineKm)
    {
        if (!straightLineKm.HasValue ||
            double.IsNaN(straightLineKm.Value) ||
            double.IsInfinity(straightLineKm.Value))
        {
            return RadiusMatchType.UnknownLocation;
        }

        double km = straightLineKm.Value;
        double normal = (double)(normalRadius ?? 0);

        if (normalRadius.HasValue && normal > 0 && km <= normal)
        {
            return RadiusMatchType.WithinNormalRadius;
        }

        if (IsExtendedRadiusEligible(
                teachingMode,
                teachOutsideRadius,
                normalRadius,
                maximumExtendedRadius) &&
            km <= maximumExtendedRadius!.Value)
        {
            return RadiusMatchType.WithinExtendedRadius;
        }

        return RadiusMatchType.OutsideAllRadii;
    }

    /// <summary>
    /// Convenience overload that computes the distance from the stored
    /// tutor/student coordinates. Used by the payment paths
    /// (mark-course-done / leave-course) so the charged fee is always
    /// recalculated server-side from database coordinates.
    /// </summary>
    public static RadiusMatchType EvaluateMatch(
        Tutor? tutor,
        double? studentLat,
        double? studentLng)
    {
        if (tutor == null ||
            !tutor.Latitude.HasValue || !tutor.Longitude.HasValue ||
            !studentLat.HasValue || !studentLng.HasValue ||
            !TravelTimeService.IsValidCoordinate(tutor.Latitude, tutor.Longitude) ||
            !TravelTimeService.IsValidCoordinate(studentLat, studentLng))
        {
            return RadiusMatchType.UnknownLocation;
        }

        double km = CalculateDistanceKm(
            studentLat.Value,
            studentLng.Value,
            tutor.Latitude!.Value,
            tutor.Longitude!.Value);

        return EvaluateMatch(
            tutor.TeachingMode,
            tutor.TeachOutsideRadius,
            tutor.Radius,
            tutor.MaximumExtendedRadius,
            km);
    }

    /// <summary>
    /// Fee multiplier for a match type: 2 only for extended-radius matches,
    /// always 1 otherwise (never double-charged inside the normal radius).
    /// </summary>
    public static decimal GetFeeMultiplier(RadiusMatchType matchType)
    {
        return matchType == RadiusMatchType.WithinExtendedRadius
            ? ExtendedRadiusFeeMultiplier
            : 1m;
    }

    /// <summary>
    /// Applies the multiplier to a normal hourly rate.
    /// </summary>
    public static decimal ApplyFeeMultiplier(decimal normalHourlyRate, RadiusMatchType matchType)
    {
        return normalHourlyRate * GetFeeMultiplier(matchType);
    }
}
