using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

public partial class Request
{
    public int RequestId { get; set; }

    public int? StudentId { get; set; }

    public int? TutorId { get; set; }

    public int? CourseId { get; set; }

    public DateTime? RequestDate { get; set; }
    // Original class date before rescheduling
    public DateOnly? OriginalClassDate { get; set; }
    public string? Status { get; set; }

    public string? Time { get; set; }

    public DateOnly? ClassDate { get; set; }

    public string? Day { get; set; }

    public string? RequestType { get; set; }

    public int? ParentRequestId { get; set; }

    public string? LearningMode { get; set; }

    public int? LearningDuration { get; set; }

    public string? LearningDurationUnit { get; set; }

    public int? RequestGroupId { get; set; }

    public int? TutorSequence { get; set; }

    public DateTime? ResponseDeadline { get; set; }

    public int? StudyGroupId { get; set; }

    // Immutable quote snapshot for outside-radius teaching requests.
    public bool IsOutsideRadius { get; set; }
    public decimal? ExtraTravelDistanceKm { get; set; }
    public int? ExtraTravelTimeMinutes { get; set; }
    public decimal AdditionalTravelFee { get; set; }

    public virtual Course? Course { get; set; }

    public virtual RequestGroup? RequestGroup { get; set; }

    public virtual Student? Student { get; set; }

    public virtual StudyGroup? StudyGroup { get; set; }

    public virtual Tutor? Tutor { get; set; }
}




























//using System;
//using System.Collections.Generic;

//namespace HouseofTutorAPI.Models;

//public partial class Request
//{
//    public int RequestId { get; set; }

//    public int? StudentId { get; set; }

//    public int? TutorId { get; set; }

//    public int? CourseId { get; set; }

//    public DateTime? RequestDate { get; set; }
//    // Original class date before rescheduling
//    public DateOnly? OriginalClassDate { get; set; }
//    public string? Status { get; set; }

//    public string? Time { get; set; }

//    public DateOnly? ClassDate { get; set; }

//    public string? Day { get; set; }

//    public string? RequestType { get; set; }

//    public int? ParentRequestId { get; set; }

//    public string? LearningMode { get; set; }

//    public int? LearningDuration { get; set; }

//    public string? LearningDurationUnit { get; set; }

//    public int? RequestGroupId { get; set; }

//    public int? TutorSequence { get; set; }

//    public DateTime? ResponseDeadline { get; set; }

//    public int? StudyGroupId { get; set; }

//    public virtual Course? Course { get; set; }

//    public virtual RequestGroup? RequestGroup { get; set; }

//    public virtual Student? Student { get; set; }

//    public virtual StudyGroup? StudyGroup { get; set; }

//    public virtual Tutor? Tutor { get; set; }
//}