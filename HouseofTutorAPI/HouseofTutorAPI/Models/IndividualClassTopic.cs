using System;

namespace HouseofTutorAPI.Models;

/// <summary>
/// A Course_Topic covered in one individual class. Same idea as Group_Class_Topic,
/// kept as its own join table because the individual class is a Request row, not a
/// Group_Class row.
/// </summary>
public partial class IndividualClassTopic
{
    public int IndividualClassTopicId { get; set; }

    public int IndividualAttendanceId { get; set; }

    public int TopicId { get; set; }

    public DateTime? CreatedDate { get; set; }

    public virtual IndividualClassAttendance Attendance { get; set; } = null!;

    public virtual CourseTopic Topic { get; set; } = null!;
}