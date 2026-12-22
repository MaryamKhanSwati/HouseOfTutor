namespace HouseofTutorAPI.Models;

public partial class GroupClassTopic
{
    public int GroupClassTopicId { get; set; }
    public int GroupClassId { get; set; }
    public int TopicId { get; set; }
    public DateTime? CreatedDate { get; set; }

    public virtual GroupClass GroupClass { get; set; } = null!;
    public virtual CourseTopic Topic { get; set; } = null!;
}
