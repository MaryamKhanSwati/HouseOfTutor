namespace HouseofTutorAPI.Models
{
    public sealed class AssessmentSubmissionFile
    {
        public int FileId { get; set; }
        public int AssessmentStudentId { get; set; }
        public string OriginalName { get; set; } = "";
        public string StoredName { get; set; } = "";
        public string ContentType { get; set; } = "";
        public long SizeBytes { get; set; }
        public DateTime UploadedAt { get; set; }
        public bool IsCurrent { get; set; } = true;
        public AssessmentStudent AssessmentStudent { get; set; } = null!;
    }
}
