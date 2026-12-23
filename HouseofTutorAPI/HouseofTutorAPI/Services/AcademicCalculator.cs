namespace HouseofTutorAPI.Services;

/// <summary>One assessment as it applies to one student.</summary>
public sealed record AcademicResult(
    int AssessmentId, int RootId, int StudentId, int CourseId, int TutorId, string Type, string Title,
    DateOnly Date, decimal Total, decimal Passing, decimal? Obtained, bool IsAbsent, bool IsPublished,
    string? Feedback, int[] TopicIds)
{
    /// <summary>Only a published mark counts. Draft and absent results have no percentage.</summary>
    public decimal? Percentage =>
        IsPublished && !IsAbsent && Obtained.HasValue && Total > 0
            ? AcademicCalculator.Percentage(Obtained.Value, Total)
            : null;

    public bool? Passed => Percentage == null ? null : Obtained >= Passing;
}

/// <summary>All academic arithmetic. No database access, so it can be tested directly.</summary>
public static class AcademicCalculator
{
    public static decimal Percentage(decimal obtained, decimal total) =>
        total <= 0 ? 0 : Math.Round(obtained / total * 100m, 2);

    public static decimal? Average(IEnumerable<decimal> values)
    {
        var list = values.ToList();
        return list.Count == 0 ? null : Math.Round(list.Average(), 2);
    }

    public static string TopicStatus(decimal average, decimal weak, decimal strong) =>
        average < weak ? "Weak" : average >= strong ? "Strong" : "Good";

    public static string? ValidateMarks(decimal? marks, bool isAbsent, decimal total)
    {
        if (isAbsent) return marks == null ? null : "An absent student cannot also have marks.";
        if (marks == null) return null;
        if (marks < 0) return "Marks cannot be negative.";
        if (marks > total) return $"Marks cannot be more than the total ({total:0.##}).";
        return decimal.Round(marks.Value, 2) == marks ? null : "Use at most two decimal places.";
    }

    /// <summary>
    /// The one result that counts for each original assessment and its retakes. A retake the
    /// student missed, or whose result is not published yet, never replaces a real result.
    /// </summary>
    public static List<AcademicResult> Effective(IEnumerable<AcademicResult> results, string policy) =>
        results.GroupBy(r => (r.StudentId, r.RootId)).Select(group =>
        {
            var attempts = group.OrderBy(r => r.Date).ThenBy(r => r.AssessmentId).ToList();
            var marked = attempts.Where(r => r.Percentage != null).ToList();
            if (marked.Count == 0)
                return attempts.LastOrDefault(r => r.IsPublished) ?? attempts[^1];
            return policy switch
            {
                "Best" => marked.MaxBy(r => r.Percentage)!,
                "Original" => marked[0],
                _ => marked[^1]
            };
        }).ToList();

    /// <summary>
    /// The latest results against the ones just before them (up to three on each side), for one
    /// student in one subject. Needs two results.
    /// </summary>
    public static (string Status, decimal? Change) Trend(IEnumerable<AcademicResult> results, decimal margin)
    {
        var values = results.Where(r => r.Percentage != null)
            .OrderBy(r => r.Date).ThenBy(r => r.AssessmentId)
            .Select(r => r.Percentage!.Value).ToList();
        if (values.Count < 2) return ("NotEnoughData", null);

        var size = Math.Min(3, values.Count / 2);
        var recent = values.TakeLast(size).Average();
        var earlier = values.Skip(values.Count - 2 * size).Take(size).Average();
        var change = Math.Round(recent - earlier, 2);
        return (change > margin ? "Improving" : change < -margin ? "Declining" : "Consistent", change);
    }

    /// <summary>Trend across subjects: each subject is compared with itself, then the changes are averaged.</summary>
    public static (string Status, decimal? Change) OverallTrend(IEnumerable<AcademicResult> results, decimal margin)
    {
        var changes = results.GroupBy(r => r.CourseId)
            .Select(g => Trend(g, margin).Change).Where(c => c != null).Select(c => c!.Value).ToList();
        if (changes.Count == 0) return ("NotEnoughData", null);
        var change = Math.Round(changes.Average(), 2);
        return (change > margin ? "Improving" : change < -margin ? "Declining" : "Consistent", change);
    }

    /// <summary>"Consistently weak": at least three results and each of the latest three is below the threshold.</summary>
    public static bool ConsistentlyWeak(IEnumerable<AcademicResult> results, decimal weak)
    {
        var latest = results.Where(r => r.Percentage != null)
            .OrderByDescending(r => r.Date).ThenByDescending(r => r.AssessmentId).Take(3).ToList();
        return latest.Count == 3 && latest.All(r => r.Percentage < weak);
    }

    public static string AssignmentStatus(DateTime? submittedAt, bool isLate, DateTime? reviewedAt, DateTime? publishedAt) =>
        publishedAt != null ? "Published"
        : reviewedAt != null ? "Reviewed"
        : submittedAt == null ? "Pending"
        : isLate ? "Late Submitted" : "Submitted";

    /// <summary>
    /// A first submission is accepted until the tutor closes the assignment (marked late after the
    /// deadline). Changing a submission needs an open deadline or the tutor's permission.
    /// </summary>
    public static string? SubmissionBlock(string assessmentStatus, DateTime deadline, DateTime now,
        DateTime? submittedAt, DateTime? reviewedAt, DateTime? publishedAt, DateTime? resubmissionUntil)
    {
        if (publishedAt != null) return "The result is already published.";
        if (resubmissionUntil != null && now <= resubmissionUntil) return null;
        if (assessmentStatus != "Published") return "This assignment is closed.";
        if (reviewedAt != null) return "Your submission has been reviewed and can no longer be changed.";
        if (submittedAt != null && now > deadline)
            return "The deadline has passed. Ask your tutor to allow resubmission.";
        return null;
    }
}
