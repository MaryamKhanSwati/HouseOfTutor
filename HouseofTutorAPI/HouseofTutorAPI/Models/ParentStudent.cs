namespace HouseofTutorAPI.Models;

public partial class ParentStudent
{
    public int ParentStudentId { get; set; }
    public int ParentUserId { get; set; }
    public int StudentId { get; set; }
    public string Status { get; set; } = "Active";
    public DateTime CreatedAt { get; set; }
    public string? Relationship { get; set; }
    public DateTime? CreatedDate { get; set; }
}