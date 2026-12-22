namespace HouseofTutorAPI.Models;

public partial class CourseTopic
{
    public int TopicId { get; set; }
    public int CourseId { get; set; }
    public string TopicName { get; set; } = null!;
    public string? Description { get; set; }
    public int? TopicOrder { get; set; }
    public string Status { get; set; } = "Active";
    public DateTime? CreatedDate { get; set; }

    public virtual Course Course { get; set; } = null!;
}