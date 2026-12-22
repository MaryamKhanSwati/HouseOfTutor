namespace HouseofTutorAPI.Models;

public partial class MakeupClassStudent
{
    public int MakeupStudentId { get; set; }
    public int MakeupClassId { get; set; }
    public int StudentId { get; set; }
    public string InvitationStatus { get; set; } = "Invited";
    public string? AttendanceStatus { get; set; }
    public DateTime? SelectedDate { get; set; }
    public string? Remarks { get; set; }

    public virtual MakeupClass MakeupClass { get; set; } = null!;
}