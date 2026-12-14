using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

public partial class User
{
    public int UserId { get; set; }

    public string? FullName { get; set; }

    public string? Email { get; set; }

    public string? Phone { get; set; }

    public string? Cnic { get; set; }

    public string? Password { get; set; }

    public string? Role { get; set; }

    // These map to Users.account_status and Users.account_status_changed_at.
    public string AccountStatus { get; set; } = "Active";

    public DateTime AccountStatusChangedAt { get; set; }

    public virtual ICollection<Student> Students { get; set; } = new List<Student>();

    public virtual ICollection<TutorCourseEvidence> TutorCourseEvidences { get; set; } = new List<TutorCourseEvidence>();

    public virtual ICollection<TutorCourse> TutorCourses { get; set; } = new List<TutorCourse>();

    public virtual ICollection<Tutor> Tutors { get; set; } = new List<Tutor>();

    public virtual ICollection<AccountRestoreRequest> AccountRestoreRequests { get; set; } = new List<AccountRestoreRequest>();

    public virtual ICollection<AccountRestoreRequest> AccountRestoreRequestsReviewed { get; set; } = new List<AccountRestoreRequest>();
}

















































//using System;
//using System.Collections.Generic;

//namespace HouseofTutorAPI.Models;

//public partial class User
//{
//    public int UserId { get; set; }

//    public string? FullName { get; set; }

//    public string? Email { get; set; }

//    public string? Phone { get; set; }

//    public string? Cnic { get; set; }

//    public string? Password { get; set; }

//    public string? Role { get; set; }

//    public virtual ICollection<Student> Students { get; set; } = new List<Student>();

//    public virtual ICollection<TutorCourseEvidence> TutorCourseEvidences { get; set; } = new List<TutorCourseEvidence>();

//    public virtual ICollection<TutorCourse> TutorCourses { get; set; } = new List<TutorCourse>();

//    public virtual ICollection<Tutor> Tutors { get; set; } = new List<Tutor>();
//}






















//using System;
//using System.Collections.Generic;

//namespace HouseofTutorAPI.Models;

//public partial class User
//{
//    public int UserId { get; set; }

//    public string? FullName { get; set; }

//    public string? Email { get; set; }

//    public string? Phone { get; set; }

//    public string? Cnic { get; set; }

//    public string? Password { get; set; }

//    public string? Role { get; set; }

//    public virtual ICollection<Student> Students { get; set; } = new List<Student>();

//    public virtual ICollection<TutorCourseEvidence> TutorCourseEvidences { get; set; } = new List<TutorCourseEvidence>();

//    public virtual ICollection<TutorCourse> TutorCourses { get; set; } = new List<TutorCourse>();

//    public virtual ICollection<Tutor> Tutors { get; set; } = new List<Tutor>();
//}
