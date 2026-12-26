using System;

namespace HouseofTutorAPI.Models;

/// <summary>A student invited to a make-up class.</summary>
public partial class MakeupClassStudent
{
    public int MakeupStudentId { get; set; }

    public int MakeupClassId { get; set; }

    public int StudentId { get; set; }

    // Invited | Rejected (released / cancelled)
    public string InvitationStatus { get; set; } = "Invited";

    // Present | Absent | Late | Excused (filled when the class is completed)
    public string? AttendanceStatus { get; set; }

    public DateTime? SelectedDate { get; set; }

    public string? Remarks { get; set; }

    // The Study_Group_Fee this class was billed in, null = not billed
    public int? GroupFeeId { get; set; }

    public virtual MakeupClass MakeupClass { get; set; } = null!;
}