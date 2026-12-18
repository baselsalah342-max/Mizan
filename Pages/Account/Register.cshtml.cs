using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Account;

[EnableRateLimiting("account-forms")]
public class RegisterModel(AccountStore accounts, AccountPasswords passwords, ILogger<RegisterModel> logger) : PageModel
{
    [BindProperty] public RegisterInput Input { get; set; } = new();
    [TempData] public string? Feedback { get; set; }

    public IActionResult OnGet() => User.Identity?.IsAuthenticated == true
        ? RedirectToPage(AccountAccess.Home(User))
        : Page();

    public async Task<IActionResult> OnPostAsync(CancellationToken cancellationToken)
    {
        var password = Input.Password;
        Input.Password = "";
        Input.Confirmation = "";
        ModelState.SetModelValue("Input.Password", null, null);
        ModelState.SetModelValue("Input.Confirmation", null, null);
        if (User.Identity?.IsAuthenticated == true) return RedirectToPage(AccountAccess.Home(User));
        if (Input.FullName?.Trim().Length < 2) ModelState.AddModelError("Input.FullName", "Enter at least two characters for your name.");
        if (!ModelState.IsValid) return Page();

        if (accounts.Configured)
        {
            try
            {
                await accounts.RegisterInvestorAsync(Input.FullName!.Trim(), Input.Email, passwords.Hash(password), Input.RiskLevel, cancellationToken);
                Feedback = "Your Investor account was created. Sign in to continue.";
                return RedirectToPage("/Account/Login");
            }
            catch (SqlException exception) when (exception.Number is 2601 or 2627)
            {
                ModelState.AddModelError("Input.Email", "An account already uses that email address.");
                return Page();
            }
            catch (SqlException exception)
            {
                logger.LogWarning("Registration unavailable (SQL error {Number}).", exception.Number);
            }
        }

        ModelState.AddModelError("", "Registration is temporarily unavailable. Try again later.");
        Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        return Page();
    }

    public class RegisterInput
    {
        [Required, StringLength(100, MinimumLength = 2)] public string FullName { get; set; } = "";
        [Required, EmailAddress, StringLength(254)] public string Email { get; set; } = "";
        [Required, StringLength(128, MinimumLength = 12), DataType(DataType.Password)] public string Password { get; set; } = "";
        [Required, Compare(nameof(Password)), DataType(DataType.Password)] public string Confirmation { get; set; } = "";
        [RegularExpression("^(Low|Medium|High)$", ErrorMessage = "Select a listed risk level, or leave it blank.")]
        public string? RiskLevel { get; set; }
    }
}
