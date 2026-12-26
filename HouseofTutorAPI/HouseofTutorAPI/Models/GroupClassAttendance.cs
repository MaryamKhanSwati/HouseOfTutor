using System;

namespace HouseofTutorAPI.Models;

/// <summary>One student's attendance in one group class.</summary>
public partial class GroupClassAttendance
{
    public int AttendanceId { get; set; }

    public int GroupClassId { get; set; }

    public int StudentId { get; set; }

    // null = not billed yet, 0 = waived, otherwise the Study_Group_Fee it was billed on
    public int? GroupFeeId { get; set; }

    // Present | Absent | Late | Excused
    public string AttendanceStatus { get; set; } = null!;

    public int MarkedByTutorId { get; set; }

    public DateTime? MarkedDate { get; set; }

    public string? Remarks { get; set; }

    // ------------------------------------------------------------------
    // Student verification (separate from the attendance status above).
    // Existing rows are backfilled to "Accepted" by the SQL script so old
    // history keeps behaving exactly as before.
    // ------------------------------------------------------------------

    // Pending | Accepted | Rejected
    public string? VerificationStatus { get; set; } = "Pending";

    /// <summary>Reason the student gave when rejecting the submission.</summary>
    public string? RejectionReason { get; set; }

    /// <summary>When the tutor last submitted/updated this attendance row.</summary>
    public DateTime? SubmittedDate { get; set; }

    public DateTime? VerifiedDate { get; set; }

    public virtual GroupClass GroupClass { get; set; } = null!;
}