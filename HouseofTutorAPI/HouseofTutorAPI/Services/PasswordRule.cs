namespace HouseofTutorAPI.Services;

/// <summary>Rules for a new password, shared by registration and change password.</summary>
public static class PasswordRule
{
    /// <summary>The problem to show the user, or null when the password is strong enough.</summary>
    public static string? Problem(string password)
    {
        if (password.Length < 8) return "Password must be at least 8 characters long.";
        if (password.Length > 100) return "Password can be at most 100 characters long.";
        if (!password.Any(char.IsUpper)) return "Password must contain at least one capital letter (A-Z).";
        if (!password.Any(char.IsLower)) return "Password must contain at least one small letter (a-z).";
        if (!password.Any(char.IsDigit)) return "Password must contain at least one number (0-9).";
        if (!password.Any(c => !char.IsLetterOrDigit(c)))
            return "Password must contain at least one special character (@, #, $, !, etc.).";
        return null;
    }
}
