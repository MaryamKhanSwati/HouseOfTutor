using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

/// <summary>
/// One conducted LT (Non-Visiting) group study class: the topics covered and
/// the attendance of every student in the group.
/// </summary>
public partial class GroupClass
{
    public int GroupClassId { get; set; }

    public int StudyGroupId { get; set; }

    public int TutorId { get; set; }

    public int CourseId { get; set; }

    public DateOnly ClassDate { get; set; }

    public TimeOnly StartTime { get; set; }

    public TimeOnly EndTime { get; set; }

    // Tutor rate x hours when attendance was saved; null = never charged
    public decimal? SessionPrice { get; set; }

    // Scheduled | Completed | Cancelled
    public string Status { get; set; } = "Scheduled";

    public string? Remarks { get; set; }

    public DateTime? CreatedDate { get; set; }

    public virtual StudyGroup StudyGroup { get; set; } = null!;

    public virtual ICollection<GroupClassTopic> Topics { get; set; } = new List<GroupClassTopic>();

    public virtual ICollection<GroupClassAttendance> Attendance { get; set; } = new List<GroupClassAttendance>();
}