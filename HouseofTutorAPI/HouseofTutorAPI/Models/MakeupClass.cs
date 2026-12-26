using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

/// <summary>
/// A make-up class a Non-Visiting tutor schedules for the topics a student
/// missed. A student is "required" until they attend it (or are released).
/// </summary>
public partial class MakeupClass
{
    public int MakeupClassId { get; set; }

    public int TutorId { get; set; }

    public int CourseId { get; set; }

    // Exactly one of these is set: a study group, or a single student
    public int? StudyGroupId { get; set; }

    public int? StudentId { get; set; }

    public DateOnly ClassDate { get; set; }

    public TimeOnly StartTime { get; set; }

    public TimeOnly EndTime { get; set; }

    // Scheduled | Completed | Cancelled
    public string Status { get; set; } = "Scheduled";

    public string? Remarks { get; set; }

    public DateTime? CreatedDate { get; set; }

    // Set when attendance is first saved. Null = not held yet, or held before make-ups were charged
    public decimal? SessionPrice { get; set; }

    // One-to-one only: the booking whose course fee pays for this class
    public int? RequestGroupId { get; set; }

    public virtual StudyGroup? StudyGroup { get; set; }

    public virtual ICollection<MakeupClassTopic> Topics { get; set; } = new List<MakeupClassTopic>();

    public virtual ICollection<MakeupClassStudent> Students { get; set; } = new List<MakeupClassStudent>();
}