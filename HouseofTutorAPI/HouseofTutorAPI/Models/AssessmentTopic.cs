using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Models;

public sealed class AssessmentTopic
{
    public int AssessmentId { get; set; }
    public int TopicId { get; set; }
    public Assessment Assessment { get; set; } = null!;
}