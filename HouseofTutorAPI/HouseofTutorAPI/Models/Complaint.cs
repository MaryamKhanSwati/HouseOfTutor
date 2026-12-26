namespace HouseofTutorAPI.Models;

public sealed class Complaint
{
    public int ComplaintId { get; set; }
    public int ComplainantUserId { get; set; }
    public int? AccusedUserId { get; set; } // null = a parent's complaint to the admin
    public int? RelatedRequestId { get; set; }
    public string ComplaintReason { get; set; } = null!;
    public string? OtherReason { get; set; }
    public string ComplaintDescription { get; set; } = null!;
    public string Status { get; set; } = "Pending";
    public string? AdminResponse { get; set; }
    public int? ReviewedByUserId { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime UpdatedAt { get; set; }
    public DateTime? ResolvedAt { get; set; }
}