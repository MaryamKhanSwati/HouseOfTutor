namespace HouseofTutorAPI.Models
{
    public sealed class AcademicSetting
    {
        public byte SettingId { get; set; } = 1;
        public decimal WeakThreshold { get; set; }
        public decimal StrongThreshold { get; set; }
        public decimal TrendMargin { get; set; }
        public int DeadlineReminderHours { get; set; }
        public string RetakePolicy { get; set; } = "Latest";
        public int? UpdatedByUserId { get; set; }
        public DateTime? UpdatedAt { get; set; }
    }
}
