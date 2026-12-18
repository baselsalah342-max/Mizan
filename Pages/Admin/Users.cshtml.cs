using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Admin;

public class UsersModel(AccountStore accounts, AccountPasswords passwords, ILogger<UsersModel> logger) : PageModel
{
    [BindProperty(SupportsGet = true), StringLength(100)] public string? Search { get; set; }
    [BindProperty(SupportsGet = true)] public string? Role { get; set; }
    [BindProperty(SupportsGet = true)] public string? Status { get; set; }
    public UserInput Input { get; private set; } = new();
    [TempData] public string? Feedback { get; set; }

    public IReadOnlyList<ManagedAccount> Users { get; private set; } = [];
    public bool ShowForm { get; private set; }
    public int ActorId => AccountAccess.UserId(User);

    public async Task<IActionResult> OnGetAsync(int? edit, bool invite, CancellationToken cancellationToken)
    {
        ShowForm = edit.HasValue || invite;
        if (Role is not null && !AccountAccess.Roles.Contains(Role))
            ModelState.AddModelError(nameof(Role), "Choose a listed role.");
        if (Status is not null && Status is not ("Active" or "Suspended"))
            ModelState.AddModelError(nameof(Status), "Choose a listed account status.");
        if (!ModelState.IsValid) return Page();

        try
        {
            Users = await accounts.ListUsersAsync(ActorId, Search, Role, Status, cancellationToken);
            if (edit.HasValue)
            {
                var target = Users.SingleOrDefault(user => user.Id == edit);
                if (target is null) return NotFound();
                Input = new() { Id = target.Id, Name = target.Name, Email = target.Email, Role = target.Role, Status = target.Status };
            }
            return Page();
        }
        catch (SqlException exception) { return AccountError(exception); }
    }

    public async Task<IActionResult> OnPostSaveAsync([Bind(Prefix = "Input")] UserInput input, CancellationToken cancellationToken)
    {
        ShowForm = true;
        Input = input;
        var initialPassword = Input.InitialPassword;
        Input.InitialPassword = null;
        if (ModelState.ContainsKey("Input.InitialPassword")) ModelState.SetModelValue("Input.InitialPassword", null, null);
        if (!AccountAccess.Roles.Contains(Input.Role)) ModelState.AddModelError("Input.Role", "Choose a listed role.");
        if (Input.Status is not ("Active" or "Suspended")) ModelState.AddModelError("Input.Status", "Choose a listed status.");
        if (Input.Name?.Trim().Length < 2) ModelState.AddModelError("Input.Name", "Enter at least two characters.");
        if (Input.Id is null && string.IsNullOrWhiteSpace(initialPassword))
            ModelState.AddModelError("Input.InitialPassword", "Enter an initial password.");

        try
        {
            Users = await accounts.ListUsersAsync(ActorId, null, null, null, cancellationToken);
            if (!ModelState.IsValid) return Page();

            if (Input.Id is { } id)
            {
                var target = Users.SingleOrDefault(user => user.Id == id);
                if (target is null) return NotFound();
                await accounts.EditUserAsync(ActorId, target with
                {
                    Name = Input.Name!.Trim(), Email = Input.Email, Role = Input.Role, Status = Input.Status,
                    Risk = Input.Role == AccountAccess.Investor ? target.Risk : null
                }, cancellationToken);
                Feedback = "Account updated.";
            }
            else
            {
                await accounts.ProvisionAsync(ActorId, Input.Name!.Trim(), Input.Email, passwords.Hash(initialPassword!), Input.Role, cancellationToken);
                Feedback = "Account created.";
            }
            return RedirectToPage();
        }
        catch (SqlException exception) { return AccountError(exception); }
    }

    public async Task<IActionResult> OnPostSuspendAsync(int id, CancellationToken cancellationToken)
    {
        if (!ModelState.IsValid || id <= 0) return BadRequest();
        try
        {
            await accounts.SuspendAsync(ActorId, id, cancellationToken);
            Feedback = "Account suspended.";
            return RedirectToPage();
        }
        catch (SqlException exception)
        {
            if (exception.Number == 51027)
                Users = await accounts.ListUsersAsync(ActorId, null, null, null, cancellationToken);
            return AccountError(exception);
        }
    }

    private IActionResult AccountError(SqlException exception)
    {
        switch (exception.Number)
        {
            case 51000: return Forbid();
            case 51028: return NotFound();
            case 51027:
                ModelState.AddModelError("", "You cannot suspend your own account or remove your own Admin role.");
                return Page();
            case 51029 or 51030:
                ModelState.AddModelError("Input.Role", "This user's existing records require their current role.");
                return Page();
            case 2601 or 2627:
                ModelState.AddModelError("Input.Email", "An account already uses that email address.");
                return Page();
            default:
                logger.LogWarning("Account management unavailable (SQL error {Number}).", exception.Number);
                ModelState.AddModelError("", "Account management is temporarily unavailable.");
                Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
                return Page();
        }
    }

    public class UserInput
    {
        public int? Id { get; set; }
        [Required, StringLength(100, MinimumLength = 2)] public string Name { get; set; } = "";
        [Required, EmailAddress, StringLength(254)] public string Email { get; set; } = "";
        [Required] public string Role { get; set; } = AccountAccess.Investor;
        [Required] public string Status { get; set; } = "Active";
        [StringLength(128, MinimumLength = 12), DataType(DataType.Password)] public string? InitialPassword { get; set; }
    }
}
