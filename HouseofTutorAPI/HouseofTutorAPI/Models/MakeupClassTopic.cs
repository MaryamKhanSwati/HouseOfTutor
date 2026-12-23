namespace HouseofTutorAPI.Models;

/// <summary>A topic a make-up class covers (join table).</summary>
public partial class MakeupClassTopic
{
    public int MakeupTopicId { get; set; }

    public int MakeupClassId { get; set; }

    public int TopicId { get; set; }

    public virtual MakeupClass MakeupClass { get; set; } = null!;

    public virtual CourseTopic Topic { get; set; } = null!;
}