
namespace HouseofTutorAPI.Models;

public partial class TutorPaymentAccount
{
    public int AccountId { get; set; }
    public int TutorId { get; set; }
    public string BankName { get; set; } = null!;
    public string AccountHolderName { get; set; } = null!;
    public string AccountNumber { get; set; } = null!;
    public string AccountType { get; set; } = "Bank";
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; }
    public DateTime? UpdatedAt { get; set; }

    public virtual Tutor Tutor { get; set; } = null!;
}
