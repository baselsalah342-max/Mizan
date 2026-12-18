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
public class LoginModel(AccountStore accounts, AccountPasswords passwords, ILogger<LoginModel> logger) : PageModel
{
    [BindProperty] public LoginInput Input { get; set; } = new();
    [TempData] public string? Feedback { get; set; }

    public IActionResult OnGet() => User.Identity?.IsAuthenticated == true
        ? RedirectToPage(AccountAccess.Home(User))
        : Page();

    public async Task<IActionResult> OnPostAsync(CancellationToken cancellationToken)
    {
        var password = Input.Password;
        Input.Password = "";
        ModelState.SetModelValue("Input.Password", null, null);
        if (User.Identity?.IsAuthenticated == true) return RedirectToPage(AccountAccess.Home(User));
        if (!ModelState.IsValid) return Page();

        if (accounts.Configured)
        {
            try
            {
                var account = await accounts.FindByEmailAsync(Input.Email, cancellationToken);
                if (passwords.Matches(account, password))
                {
                    var principal = AccountAccess.Principal(account!);
                    await HttpContext.SignInAsync(principal);
                    return RedirectToPage(AccountAccess.Home(principal));
                }
                ModelState.AddModelError("", "The email or password is incorrect, or the account is unavailable.");
                return Page();
            }
            catch (SqlException exception)
            {
                logger.LogWarning("Sign-in unavailable (SQL error {Number}).", exception.Number);
            }
        }

        ModelState.AddModelError("", "Sign-in is temporarily unavailable. Try again later.");
        Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        return Page();
    }

    public class LoginInput
    {
        [Required, EmailAddress, StringLength(254)] public string Email { get; set; } = "";
        [Required, StringLength(128), DataType(DataType.Password)] public string Password { get; set; } = "";
    }
}
