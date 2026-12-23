using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

/// <summary>
/// A topic (chapter / sub-topic) that belongs to a subject. Tutors pick
/// these when they mark group-class attendance, and make-up classes are
/// scheduled for the ones a student missed.
/// </summary>
public partial class CourseTopic
{
    public int TopicId { get; set; }

    public int CourseId { get; set; }

    public string TopicName { get; set; } = null!;

    public string? Description { get; set; }

    public int? TopicOrder { get; set; }

    // Active | Inactive. Inactive topics stay in class history but cannot be picked again.
    public string Status { get; set; } = "Active";

    public DateTime? CreatedDate { get; set; }

    public virtual Course Course { get; set; } = null!;
}