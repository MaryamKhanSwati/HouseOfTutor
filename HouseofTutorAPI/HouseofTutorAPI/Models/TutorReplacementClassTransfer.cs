using System;
using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace HouseofTutorAPI.Models;

// One row per transferred future class (existing Request.request_id).
// The UNIQUE constraint on class_request_id guarantees the same
// remaining class can never be transferred more than once, and gives
// Admin a per-class transfer audit trail. Completed classes are NEVER
// recorded here - they stay with the previous tutor.
[Table("Tutor_Replacement_Class_Transfer")]
public sealed class TutorReplacementClassTransfer
{
    [Key, Column("class_transfer_id")]
    public int ClassTransferId { get; set; }

    [Column("replacement_request_id")]
    public int ReplacementRequestId { get; set; }

    [Column("class_request_id")]
    public int ClassRequestId { get; set; }

    [Column("from_tutor_id")]
    public int FromTutorId { get; set; }

    [Column("to_tutor_id")]
    public int ToTutorId { get; set; }

    [Column("transferred_at", TypeName = "datetime2(0)")]
    public DateTime TransferredAt { get; set; }
}
