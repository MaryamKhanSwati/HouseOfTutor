namespace HouseofTutorAPI.Models;

public sealed class ComplaintStatusHistory
{
    public int ComplaintStatusHistoryId { get; set; }
    public int ComplaintId { get; set; }
    public string? PreviousStatus { get; set; }
    public string NewStatus { get; set; } = null!;
    public string? AdminResponse { get; set; }
    public int ChangedByUserId { get; set; }
    public string ChangedByRole { get; set; } = null!;
    public DateTime CreatedAt { get; set; }
}