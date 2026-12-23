using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace HouseofTutorAPI.Models;

/// <summary>Append-only record of admin payment actions.</summary>
[Table("Payment_Admin_Audit")]
public sealed class PaymentAdminAudit
{
    [Key, Column("audit_id")]
    public int AuditId { get; set; }

    [Column("payment_id")]
    public int PaymentId { get; set; }

    [Column("admin_user_id")]
    public int AdminUserId { get; set; }

    [Column("action", TypeName = "varchar(30)")]
    public string Action { get; set; } = null!;

    [Column("previous_status", TypeName = "varchar(20)")]
    public string PreviousStatus { get; set; } = null!;

    [Column("new_status", TypeName = "varchar(20)")]
    public string NewStatus { get; set; } = null!;

    [Column("confirmation_reference", TypeName = "nvarchar(100)")]
    public string ConfirmationReference { get; set; } = null!;

    [Column("note", TypeName = "nvarchar(500)")]
    public string? Note { get; set; }

    [Column("created_at", TypeName = "datetime2(0)")]
    public DateTime CreatedAt { get; set; }
}
