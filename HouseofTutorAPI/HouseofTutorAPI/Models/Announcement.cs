namespace HouseofTutorAPI.Models;

/// <summary>A notice from the admin. Audience is All, Student, Tutor or Parent.</summary>
public partial class Announcement
{
    public int AnnouncementId { get; set; }
    public string Title { get; set; } = null!;
    public string Message { get; set; } = null!;
    public string Audience { get; set; } = "All";
    public DateTime CreatedDate { get; set; }
}
