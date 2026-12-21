using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

public partial class TutorCourseRate
{
    public int RateId { get; set; }

    public int TutorId { get; set; }

    public int CourseId { get; set; }

    public decimal HourlyRate { get; set; }

    public decimal? AdminSetMinHourlyRate { get; set; }

    public decimal? AdminSetMaxHourlyRate { get; set; }

    // --- Visiting / Non-Visiting snapshot (extension) ---
    // AdminSetMin/MaxHourlyRate above remain the APPLICABLE range snapshot
    // for this tutor (Visiting or Non-Visiting, per Tutor.TeachingMode).
    // These four columns snapshot BOTH subject ranges at the time the tutor
    // selected the course, for audit / Admin views. HourlyRate (actual fee
    // chosen by the tutor, shown to students) is unchanged.
    public decimal? VisitingAdminSetMinHourlyRate { get; set; }

    public decimal? VisitingAdminSetMaxHourlyRate { get; set; }

    public decimal? NonVisitingAdminSetMinHourlyRate { get; set; }

    public decimal? NonVisitingAdminSetMaxHourlyRate { get; set; }

    public virtual Course Course { get; set; } = null!;

    public virtual Tutor Tutor { get; set; } = null!;
}



























//using System;
//using System.Collections.Generic;

//namespace HouseofTutorAPI.Models;

//public partial class TutorCourseRate
//{
//    public int RateId { get; set; }

//    public int TutorId { get; set; }

//    public int CourseId { get; set; }

//    public decimal HourlyRate { get; set; }

//    public decimal? AdminSetMinHourlyRate { get; set; }

//    public decimal? AdminSetMaxHourlyRate { get; set; }

//    public virtual Course Course { get; set; } = null!;

//    public virtual Tutor Tutor { get; set; } = null!;
//}