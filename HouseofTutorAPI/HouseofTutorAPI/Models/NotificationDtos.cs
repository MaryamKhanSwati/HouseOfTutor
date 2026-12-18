namespace HouseofTutorAPI.Models;

public sealed class NotificationDto
{
    public long NotificationId { get; set; }
    public string NotificationType { get; set; } = "";
    public string Title { get; set; } = "";
    public string Message { get; set; } = "";
    public int? RelatedRequestId { get; set; }
    public int? RelatedPaymentId { get; set; }
    public int? RelatedClassId { get; set; }
    public bool IsRead { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime? ReadAt { get; set; }
    public string? ActionRoute { get; set; }
    public int? ActionId { get; set; }
}

public sealed class NotificationListDto
{
    public IReadOnlyList<NotificationDto> Notifications { get; init; } = Array.Empty<NotificationDto>();
    public int UnreadCount { get; init; }
}

public sealed class UnreadCountDto
{
    public int Count { get; init; }
}