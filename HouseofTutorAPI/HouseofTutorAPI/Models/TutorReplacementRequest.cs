using System;
using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace HouseofTutorAPI.Models;

// Smart Tutor Replacement & Student Transfer Management System.
// One row per replacement request; carries the complete workflow
// (student request -> admin review -> tutor assignment -> class
// transfer -> financial adjustment -> audit history).
[Table("Tutor_Replacement_Request")]
public sealed class TutorReplacementRequest
{
    [Key, Column("replacement_request_id")]
    public int ReplacementRequestId { get; set; }

    [Column("student_id")]
    public int StudentId { get; set; }

    [Column("course_id")]
    public int CourseId { get; set; }

    [Column("request_group_id")]
    public int? RequestGroupId { get; set; }

    [Column("current_tutor_id")]
    public int CurrentTutorId { get; set; }

    [Column("preferred_tutor_id")]
    public int? PreferredTutorId { get; set; }

    [Column("assigned_tutor_id")]
    public int? AssignedTutorId { get; set; }

    [Required, MaxLength(60), Column("reason", TypeName = "varchar(60)")]
    public string Reason { get; set; } = null!;

    [MaxLength(1000), Column("description", TypeName = "nvarchar(1000)")]
    public string? Description { get; set; }

    // Pending | Under Review | Approved | Rejected |
    // Tutor Assignment Pending | Completed | Cancelled
    [Required, MaxLength(30), Column("status", TypeName = "varchar(30)")]
    public string Status { get; set; } = "Pending";

    [MaxLength(1000), Column("admin_remarks", TypeName = "nvarchar(1000)")]
    public string? AdminRemarks { get; set; }

    [Column("reviewed_by_user_id")]
    public int? ReviewedByUserId { get; set; }

    [Column("reviewed_at", TypeName = "datetime2(0)")]
    public DateTime? ReviewedAt { get; set; }

    // Accepted | Rejected
    [MaxLength(20), Column("tutor_response", TypeName = "varchar(20)")]
    public string? TutorResponse { get; set; }

    [Column("tutor_response_at", TypeName = "datetime2(0)")]
    public DateTime? TutorResponseAt { get; set; }

    [MaxLength(500), Column("tutor_reject_reason", TypeName = "nvarchar(500)")]
    public string? TutorRejectReason { get; set; }

    [Column("total_classes")]
    public int? TotalClasses { get; set; }

    [Column("completed_classes")]
    public int? CompletedClasses { get; set; }

    [Column("remaining_classes")]
    public int? RemainingClasses { get; set; }

    [Column("transferred_classes")]
    public int? TransferredClasses { get; set; }

    [Column("previous_hourly_rate", TypeName = "decimal(10,2)")]
    public decimal? PreviousHourlyRate { get; set; }

    [Column("new_hourly_rate", TypeName = "decimal(10,2)")]
    public decimal? NewHourlyRate { get; set; }

    [Column("fee_difference", TypeName = "decimal(12,2)")]
    public decimal? FeeDifference { get; set; }

    // None | Pending Approval | Approved | Rejected
    [MaxLength(30), Column("financial_status", TypeName = "varchar(30)")]
    public string? FinancialStatus { get; set; }

    [Column("financial_reviewed_by")]
    public int? FinancialReviewedBy { get; set; }

    [Column("financial_reviewed_at", TypeName = "datetime2(0)")]
    public DateTime? FinancialReviewedAt { get; set; }

    [MaxLength(500), Column("financial_remarks", TypeName = "nvarchar(500)")]
    public string? FinancialRemarks { get; set; }

    [Column("request_date", TypeName = "datetime2(0)")]
    public DateTime RequestDate { get; set; }

    [Column("approval_date", TypeName = "datetime2(0)")]
    public DateTime? ApprovalDate { get; set; }

    [Column("transfer_date", TypeName = "datetime2(0)")]
    public DateTime? TransferDate { get; set; }
}
