namespace HouseofTutorAPI.Models;

public partial class InAppNotification
{
    public int NotificationId { get; set; }
    public int UserId { get; set; }
    public string Title { get; set; } = null!;
    public string Message { get; set; } = null!;
    public string NotificationType { get; set; } = null!;
    public int? ReferenceId { get; set; }
    public bool IsRead { get; set; }
    public DateTime? CreatedDate { get; set; }
}