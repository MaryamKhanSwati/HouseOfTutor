using HouseofTutorAPI.Models;

public sealed class Assessment
{
    public int AssessmentId { get; set; }
    public int TutorId { get; set; }
    public int CourseId { get; set; }
    /// <summary>Null means all of the tutor's students in the course.</summary>
    public int? StudyGroupId { get; set; }
    public string AssessmentType { get; set; } = "Quiz";
    public string Title { get; set; } = "";
    public string? Description { get; set; }
    public string? Instructions { get; set; }
    public string? QuestionFileStored { get; set; }
    public string? QuestionFileName { get; set; }

    public decimal TotalMarks { get; set; }
    public decimal PassingMarks { get; set; }
    public DateOnly AssessmentDate { get; set; }
    /// <summary>Pakistan time. Assignments only.</summary>
    public DateTime? SubmissionDeadline { get; set; }
    public string Status { get; set; } = "Draft";
    public int? RetakeOfAssessmentId { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime? UpdatedAt { get; set; }
    public DateTime? PublishedAt { get; set; }
    public DateTime? ClosedAt { get; set; }

    public List<AssessmentTopic> Topics { get; set; } = new();
    public List<AssessmentStudent> Students { get; set; } = new();
}
