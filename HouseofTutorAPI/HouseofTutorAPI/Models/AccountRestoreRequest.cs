using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

public partial class AccountRestoreRequest
{
    public int RestoreRequestId { get; set; }

    public int UserId { get; set; }

    public string? RequestMessage { get; set; }

    public string RequestStatus { get; set; } = "Pending"!;

    public DateTime RequestedAt { get; set; }

    public int? ReviewedByUserId { get; set; }

    public DateTime? ReviewedAt { get; set; }

    public string? AdminRemarks { get; set; }

    public virtual User? ReviewedByUser { get; set; }

    public virtual User User { get; set; } = null!;
}

