namespace HouseofTutorAPI.Models;

/// <summary>What one student owes for the study group classes they attended.</summary>
public partial class StudyGroupFee
{
    public int GroupFeeId { get; set; }
    public int StudyGroupId { get; set; }
    public int StudentId { get; set; }
    public int TutorId { get; set; }
    public int CourseId { get; set; }
    public decimal Amount { get; set; }
    public int Sessions { get; set; }
    public DateTime CreatedDate { get; set; }
    public virtual StudyGroup StudyGroup { get; set; } = null!;
}
