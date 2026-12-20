using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace HouseofTutorAPI.Models;

[Table("Class_Cancellation_Request")]
public sealed class ClassCancellationRequest
{
    [Key, Column("cancellation_id")]
    public int CancellationId { get; set; }

    [Column("request_id")]
    public int RequestId { get; set; }

    [Required, MaxLength(10), Column("initiated_by_role", TypeName = "varchar(10)")]
    public string InitiatedByRole { get; set; } = "Student";

    [Required, MaxLength(1000), Column("reason", TypeName = "nvarchar(1000)")]
    public string Reason { get; set; } = null!;

    [Required, MaxLength(20), Column("status", TypeName = "varchar(20)")]
    public string Status { get; set; } = "Pending";

    [Column("cancellation_fee", TypeName = "decimal(10,2)")]
    public decimal CancellationFee { get; set; }

    [Column("is_late")]
    public bool IsLate { get; set; }

    [Column("requested_at", TypeName = "datetime2(0)")]
    public DateTime RequestedAt { get; set; }

    [Column("decided_at", TypeName = "datetime2(0)")]
    public DateTime? DecidedAt { get; set; }

    [MaxLength(1000), Column("tutor_response", TypeName = "nvarchar(1000)")]
    public string? TutorResponse { get; set; }
}

public sealed record CancellationQuoteDto(
    int RequestId,
    DateTime ClassStartsAt,
    int AllowedHours,
    decimal CancellationFee,
    bool IsLate,
    string Currency);

public sealed class CreateCancellationRequestDto
{
    [Required, StringLength(1000, MinimumLength = 3)]
    public string Reason { get; set; } = string.Empty;
}

public sealed class DecideCancellationRequestDto
{
    [Required]
    public string Decision { get; set; } = string.Empty;

    [StringLength(1000)]
    public string? Response { get; set; }
}
