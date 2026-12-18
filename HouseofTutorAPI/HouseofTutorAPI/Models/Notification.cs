using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace HouseofTutorAPI.Models;

[Table("Notification")]
public sealed class Notification
{
    [Key, Column("notification_id")]
    public long NotificationId { get; set; }

    [Column("user_id")]
    public int UserId { get; set; }

    [Required, MaxLength(40), Column("notification_type", TypeName = "varchar(40)")]
    public string NotificationType { get; set; } = null!;

    [Required, MaxLength(160), Column("title", TypeName = "nvarchar(160)")]
    public string Title { get; set; } = null!;

    [Required, MaxLength(1000), Column("message", TypeName = "nvarchar(1000)")]
    public string Message { get; set; } = null!;

    [Column("related_request_id")]
    public int? RelatedRequestId { get; set; }

    [Column("related_payment_id")]
    public int? RelatedPaymentId { get; set; }

    // A class is represented by its Request row in the existing schema.
    [Column("related_class_id")]
    public int? RelatedClassId { get; set; }

    [Column("is_read")]
    public bool IsRead { get; set; }

    [Column("created_at", TypeName = "datetime2(0)")]
    public DateTime CreatedAt { get; set; }

    [Column("read_at", TypeName = "datetime2(0)")]
    public DateTime? ReadAt { get; set; }

    [Required, MaxLength(200), Column("dedupe_key", TypeName = "varchar(200)")]
    public string DedupeKey { get; set; } = null!;

    [MaxLength(80), Column("action_route", TypeName = "varchar(80)")]
    public string? ActionRoute { get; set; }

    [Column("action_id")]
    public int? ActionId { get; set; }
}