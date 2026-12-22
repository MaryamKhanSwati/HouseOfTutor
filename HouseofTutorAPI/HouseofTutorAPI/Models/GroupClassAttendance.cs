namespace HouseofTutorAPI.Models;

public partial class GroupClassAttendance
{
    public int AttendanceId { get; set; }
    public int GroupClassId { get; set; }
    public int StudentId { get; set; }
    public string AttendanceStatus { get; set; } = null!;
    public int MarkedByTutorId { get; set; }
    public DateTime? MarkedDate { get; set; }
    public string? Remarks { get; set; }

    public virtual GroupClass GroupClass { get; set; } = null!;
}