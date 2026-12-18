using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Account;

[EnableRateLimiting("account-forms")]
public class ChangePasswordModel(AccountStore accounts, AccountPasswords passwords, ILogger<ChangePasswordModel> logger) : PageModel
{
    [BindProperty] public PasswordInput Input { get; set; } = new();
    [TempData] public string? Feedback { get; set; }

    public async Task<IActionResult> OnPostAsync(CancellationToken cancellationToken)
    {
        var currentPassword = Input.Current;
        var newPassword = Input.New;
        Input = new();
        foreach (var key in new[] { "Input.Current", "Input.New", "Input.Confirmation" })
            ModelState.SetModelValue(key, null, null);
        if (!ModelState.IsValid) return Page();
        if (currentPassword == newPassword)
        {
            ModelState.AddModelError("Input.New", "Choose a different password.");
            return Page();
        }

        try
        {
            var account = await accounts.FindByIdAsync(AccountAccess.UserId(User), cancellationToken);
            if (!passwords.Matches(account, currentPassword))
            {
                ModelState.AddModelError("Input.Current", "The current password is incorrect.");
                return Page();
            }

            await accounts.ChangePasswordAsync(account!, passwords.Hash(newPassword), cancellationToken);
            await HttpContext.SignOutAsync();
            Feedback = "Password changed. Sign in with your new password.";
            return RedirectToPage("/Account/Login");
        }
        catch (SqlException exception) when (exception.Number == 51121)
        {
            await HttpContext.SignOutAsync();
            return RedirectToPage("/Account/Login");
        }
        catch (SqlException exception)
        {
            logger.LogWarning("Password change unavailable (SQL error {Number}).", exception.Number);
            ModelState.AddModelError("", "Password change is temporarily unavailable. Try again later.");
            Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
            return Page();
        }
    }

    public class PasswordInput
    {
        [Required, StringLength(128), DataType(DataType.Password)] public string Current { get; set; } = "";
        [Required, StringLength(128, MinimumLength = 12), DataType(DataType.Password)] public string New { get; set; } = "";
        [Required, Compare(nameof(New)), DataType(DataType.Password)] public string Confirmation { get; set; } = "";
    }
}
