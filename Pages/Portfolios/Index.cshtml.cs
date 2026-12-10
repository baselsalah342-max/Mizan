using Mizan.Demo;
using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Portfolios;

public class IndexModel : PageModel
{
    public IReadOnlyList<Portfolio> Portfolios => PortfolioFixtures.All;
    public bool ShowCreate { get; private set; }
    public string? Feedback { get; private set; }

    [BindProperty, Required(ErrorMessage = "Enter a portfolio name."), StringLength(80, MinimumLength = 2, ErrorMessage = "Use 2–80 characters for the name.")]
    public string? Name { get; set; }

    public void OnGet(bool create = false) => ShowCreate = create;

    public void OnPostCreate()
    {
        ShowCreate = true;
        if (Name is not null && Name.Trim().Length < 2)
            ModelState.AddModelError(nameof(Name), "Enter at least two non-space characters.");
        if (PortfolioFixtures.All.Any(portfolio => string.Equals(portfolio.Name, Name?.Trim(), StringComparison.OrdinalIgnoreCase)))
            ModelState.AddModelError(nameof(Name), "Choose a name different from the sample portfolios.");
        if (!ModelState.IsValid) return;
        Feedback = $"Demo preview: ‘{Name!.Trim()}’ would start with no holdings. No portfolio was created.";
        ShowCreate = false;
    }
}
