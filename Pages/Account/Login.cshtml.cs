using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Account;

public class LoginModel(IWebHostEnvironment environment) : PageModel
{
    [BindProperty]
    public LoginInput Input { get; set; } = new();
    public bool IsDevelopment => environment.IsDevelopment();
    public bool Submitted { get; private set; }

    public void OnPost()
    {
        // Password fields must stay blank even when server validation fails.
        Input.Password = string.Empty;
        ModelState.SetModelValue("Input.Password", null, null);
        Submitted = ModelState.IsValid;
    }

    public class LoginInput
    {
        [Required(ErrorMessage = "Enter your email address.")]
        [EmailAddress(ErrorMessage = "Enter a valid email address.")]
        [StringLength(254, ErrorMessage = "Use no more than 254 characters.")]
        public string Email { get; set; } = string.Empty;

        [Required(ErrorMessage = "Enter your password.")]
        [StringLength(128, ErrorMessage = "Use no more than 128 characters.")]
        [DataType(DataType.Password)]
        public string Password { get; set; } = string.Empty;
    }
}
