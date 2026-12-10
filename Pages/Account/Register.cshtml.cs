using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Account;

public class RegisterModel : PageModel
{
    [BindProperty]
    public RegisterInput Input { get; set; } = new();
    public bool Submitted { get; private set; }

    public void OnPost()
    {
        // Registration is always an investor preview; no role is accepted from the form.
        Submitted = ModelState.IsValid;
        Input.Password = string.Empty;
        Input.Confirmation = string.Empty;
        ModelState.SetModelValue("Input.Password", null, null);
        ModelState.SetModelValue("Input.Confirmation", null, null);
    }

    public class RegisterInput
    {
        [Required(ErrorMessage = "Enter your full name.")]
        [StringLength(100, MinimumLength = 2, ErrorMessage = "Use between 2 and 100 characters for your name.")]
        public string FullName { get; set; } = string.Empty;

        [Required(ErrorMessage = "Enter your email address.")]
        [EmailAddress(ErrorMessage = "Enter a valid email address.")]
        [StringLength(254, ErrorMessage = "Use no more than 254 characters.")]
        public string Email { get; set; } = string.Empty;

        [Required(ErrorMessage = "Enter a password.")]
        [StringLength(128, MinimumLength = 8, ErrorMessage = "Use between 8 and 128 characters.")]
        [DataType(DataType.Password)]
        public string Password { get; set; } = string.Empty;

        [Required(ErrorMessage = "Confirm your password.")]
        [Compare(nameof(Password), ErrorMessage = "The passwords do not match.")]
        [DataType(DataType.Password)]
        public string Confirmation { get; set; } = string.Empty;

        [RegularExpression("^(Low|Medium|High)$", ErrorMessage = "Select a listed risk level, or leave it blank.")]
        public string? RiskLevel { get; set; }
    }
}
