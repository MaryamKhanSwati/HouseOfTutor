using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

/// <summary>
/// Attendance of ONE individual class (Visiting or Non-Visiting tutor).
///
/// An individual class already exists in the schema as a <see cref="Request"/> row
/// (status "Accepted" = scheduled, "Complete" = conducted), so this table only adds
/// the attendance + verification information and points at that class through
/// request_id. The UNIQUE index on request_id is what makes it impossible to record
/// the same class twice.
/// </summary>
public partial class IndividualClassAttendance
{
    public int IndividualAttendanceId { get; set; }

    /// <summary>The Request row that represents this single class.</summary>
    public int RequestId { get; set; }

    public int TutorId { get; set; }

    public int StudentId { get; set; }

    public int CourseId { get; set; }

    public DateOnly ClassDate { get; set; }

    public TimeOnly StartTime { get; set; }

    public TimeOnly EndTime { get; set; }

    // Present | Absent | Late | Excused
    public string AttendanceStatus { get; set; } = null!;

    // Pending | Accepted | Rejected  (student verification, separate from attendance status)
    public string? VerificationStatus { get; set; } = "Pending";

    /// <summary>Reason the student gave when rejecting the submission.</summary>
    public string? RejectionReason { get; set; }

    public string? Remarks { get; set; }

    public int MarkedByTutorId { get; set; }

    /// <summary>When the tutor last submitted the record; also part of the notification dedupe key.</summary>
    public DateTime? SubmittedDate { get; set; }

    public DateTime? VerifiedDate { get; set; }

    public DateTime? UpdatedDate { get; set; }

    public virtual Request Request { get; set; } = null!;

    public virtual ICollection<IndividualClassTopic> Topics { get; set; } = new List<IndividualClassTopic>();
}