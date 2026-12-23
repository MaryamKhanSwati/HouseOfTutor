namespace HouseofTutorAPI.Models
{
    public sealed class AssessmentMarkCorrection
    {
        public int CorrectionId { get; set; }
        public int AssessmentStudentId { get; set; }
        public decimal? OldMarks { get; set; }
        public bool OldIsAbsent { get; set; }
        public decimal? NewMarks { get; set; }
        public bool NewIsAbsent { get; set; }
        public string Reason { get; set; } = "";
        public int CorrectedByTutorId { get; set; }
        public DateTime CorrectedAt { get; set; }
    }
}
