using System.Text.Json.Serialization;

namespace HouseofTutorAPI.Models;

public sealed class LeaveCourseRequest
{
    [JsonPropertyName("request_group_id")]
    public int RequestGroupId { get; set; }
}