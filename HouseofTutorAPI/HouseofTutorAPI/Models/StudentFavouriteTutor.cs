using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

/// <summary>
/// One row per "student saved this tutor as a favourite".
///
/// Maps to the Student_Favourite_Tutor table created by
/// Migration_Student_Favourite_Tutor.sql. The (student_id, tutor_id)
/// pair is UNIQUE so the same tutor can never be favourited twice
/// by the same student.
/// </summary>
public partial class StudentFavouriteTutor
{
    public int FavouriteId { get; set; }

    public int StudentId { get; set; }

    public int TutorId { get; set; }

    public DateTime? CreatedDate { get; set; }

    public virtual Student Student { get; set; } = null!;

    public virtual Tutor Tutor { get; set; } = null!;
}
