using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Admin;

public class UsersModel : PageModel
{
    [BindProperty(SupportsGet = true), StringLength(100)] public string? Search { get; set; }
    [BindProperty(SupportsGet = true)] public string? Role { get; set; }
    [BindProperty(SupportsGet = true)] public string? Status { get; set; }
    public IReadOnlyList<PreviewUser> Users { get; private set; } = UsersFixtures.Users;
    public UserInput Input { get; set; } = new();
    public bool ShowForm { get; private set; }
    public string? Feedback { get; private set; }

    public void OnGet(int? edit, bool invite = false)
    {
        ShowForm = invite || edit.HasValue;
        if (edit.HasValue)
        {
            var user = UsersFixtures.Users.FirstOrDefault(x => x.Id == edit);
            if (user is null) ModelState.AddModelError("", "Select a known user to edit.");
            else Input = new() { Id = user.Id, Name = user.Name, Email = user.Email, Role = user.Role };
        }
        ApplyFilters();
    }

    public void OnPostSave([Bind(Prefix = "Input")] UserInput input)
    {
        Input = input;
        ShowForm = true;
        if (!UsersFixtures.Roles.Contains(input.Role)) ModelState.AddModelError("Input.Role", "Select a listed role.");
        if (input.Id.HasValue && !UsersFixtures.Users.Any(x => x.Id == input.Id))
            ModelState.AddModelError("", "Select a known user to edit.");
        if (UsersFixtures.Users.Any(x => x.Id != input.Id && string.Equals(x.Email, input.Email?.Trim(), StringComparison.OrdinalIgnoreCase)))
            ModelState.AddModelError("Input.Email", "This email already belongs to a sample user.");
        if (!ModelState.IsValid) return;
        var preview = new PreviewUser(input.Id ?? 6, input.Name.Trim(), input.Email.Trim(), input.Role, "Active", new(2026, 12, 11));
        Users = input.Id.HasValue
            ? UsersFixtures.Users.Select(x => x.Id == input.Id ? preview with { Status = x.Status, Created = x.Created } : x).ToArray()
            : UsersFixtures.Users.Append(preview).ToArray();
        Feedback = input.Id.HasValue ? "Simulated edit shown below. No user was updated; reload resets the preview." : "Simulated invitation shown below. No email was sent or account created; reload resets the preview.";
        ShowForm = false;
    }

    public void OnPostSuspend(int id)
    {
        var user = UsersFixtures.Users.FirstOrDefault(x => x.Id == id);
        if (user is null) { ModelState.AddModelError("", "Select a known user to suspend."); return; }
        if (user.Status == "Suspended") { ModelState.AddModelError("", "This sample user is already suspended."); return; }
        Users = UsersFixtures.Users.Select(x => x.Id == id ? x with { Status = "Suspended" } : x).ToArray();
        Feedback = "Simulated suspension shown below. No sign-in permissions changed; reload resets the preview.";
    }

    private void ApplyFilters()
    {
        if (!string.IsNullOrEmpty(Role) && !UsersFixtures.Roles.Contains(Role)) ModelState.AddModelError(nameof(Role), "Select a listed role.");
        if (!string.IsNullOrEmpty(Status) && Status is not ("Active" or "Suspended")) ModelState.AddModelError(nameof(Status), "Select a listed status.");
        if (!ModelState.IsValid) { Users = []; return; }
        Users = UsersFixtures.Users.Where(x => (string.IsNullOrWhiteSpace(Search) || x.Name.Contains(Search.Trim(), StringComparison.OrdinalIgnoreCase) || x.Email.Contains(Search.Trim(), StringComparison.OrdinalIgnoreCase))
            && (string.IsNullOrEmpty(Role) || x.Role == Role) && (string.IsNullOrEmpty(Status) || x.Status == Status)).ToArray();
    }

    public class UserInput
    {
        public int? Id { get; set; }
        [Required, StringLength(80)] public string Name { get; set; } = "";
        [Required, EmailAddress, StringLength(160)] public string Email { get; set; } = "";
        [Required] public string Role { get; set; } = "Investor";
    }
}
