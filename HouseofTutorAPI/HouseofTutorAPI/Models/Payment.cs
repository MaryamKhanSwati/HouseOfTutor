using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

public partial class Payment
{
    public int PaymentId { get; set; }

    public int? FeeId { get; set; }

    public decimal? Amount { get; set; }

    public string? PaymentType { get; set; }

    public DateTime? PaymentDate { get; set; }

    public string? ParentStatus { get; set; }

    public string? TutorStatus { get; set; }

    public string? Remarks { get; set; }

    public virtual StudentCourseFee? Fee { get; set; }
    public int? SubmittedByUserId { get; set; }
    public string? TransactionReference { get; set; }
    public string? PaymentProofPath { get; set; }

    public string PaymentStatus { get; set; } = "Pending";
    public string? RejectionReason { get; set; }

    public DateTime? ReviewedAt { get; set; }
    public int? ReviewedByTutorId { get; set; }
    public int? AccountId { get; set; }

    public string? PaidToBankName { get; set; }
    public string? PaidToAccountHolder { get; set; }
    public string? PaidToAccountNumber { get; set; }

}






































//using System;
//using System.Collections.Generic;

//namespace HouseofTutorAPI.Models;

//public partial class Payment
//{
//    public int PaymentId { get; set; }

//    public int? FeeId { get; set; }

//    public decimal? Amount { get; set; }

//    public string? PaymentType { get; set; }

//    public DateTime? PaymentDate { get; set; }

//    public string? ParentStatus { get; set; }

//    public string? TutorStatus { get; set; }

//    public string? Remarks { get; set; }

//    public virtual StudentCourseFee? Fee { get; set; }
//}