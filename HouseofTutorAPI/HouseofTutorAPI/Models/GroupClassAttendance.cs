using System;

namespace HouseofTutorAPI.Models;

/// <summary>One student's attendance in one group class.</summary>
public partial class GroupClassAttendance
{
    public int AttendanceId { get; set; }

    public int GroupClassId { get; set; }

    public int StudentId { get; set; }

    // Present | Absent | Late | Excused
    public string AttendanceStatus { get; set; } = null!;

    public int MarkedByTutorId { get; set; }

    public DateTime? MarkedDate { get; set; }

    public string? Remarks { get; set; }

    public virtual GroupClass GroupClass { get; set; } = null!;
}