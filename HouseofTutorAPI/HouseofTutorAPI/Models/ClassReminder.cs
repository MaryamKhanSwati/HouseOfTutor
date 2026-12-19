using System;
using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Models;

// ============================================================
// CLASS REMINDER
//
// One row per class (Request) + per recipient (Tutor / Student).
//
// Created and re-sent by ClassReminderService:
//   - first send  : when the class is exactly 15 minutes away
//   - re-sends    : while the person has NOT accepted
//   - never again : after the person has accepted (is_accepted = 1)
// ============================================================

[Table("Class_Reminder")]
[Index(nameof(RequestId), nameof(RecipientRole), IsUnique = true)]
public partial class ClassReminder
{
    [Key]
    [Column("reminder_id")]
    public int ReminderId { get; set; }

    // the confirmed class
    [Required]
    [Column("request_id")]
    public int RequestId { get; set; }

    // "Tutor" or "Student"
    [Required]
    [MaxLength(20)]
    [Column("recipient_role", TypeName = "varchar(20)")]
    public string RecipientRole { get; set; } = null!;

    [Column("tutor_id")]
    public int? TutorId { get; set; }

    [Column("student_id")]
    public int? StudentId { get; set; }

    // how many times the backend has (re)sent this reminder
    [Column("sent_count")]
    public int SentCount { get; set; }

    [Column("last_sent_at", TypeName = "datetime")]
    public DateTime? LastSentAt { get; set; }

    // true => this person accepted, backend must NEVER send again
    [Column("is_accepted")]
    public bool IsAccepted { get; set; }

    [Column("accepted_at", TypeName = "datetime")]
    public DateTime? AcceptedAt { get; set; }

    [Column("created_date", TypeName = "datetime")]
    public DateTime CreatedDate { get; set; } = DateTime.Now;

    [ForeignKey(nameof(RequestId))]
    public virtual Request? Request { get; set; }
}

