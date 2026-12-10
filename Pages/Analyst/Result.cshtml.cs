using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Analyst;

public class ResultModel : PageModel
{
    [BindProperty(SupportsGet = true)]
    public string? Ticker { get; set; } = "CLOG";
    [BindProperty, Required(ErrorMessage = "Choose a ruling.")]
    public string? Decision { get; set; }
    [BindProperty, Required(ErrorMessage = "Explain your ruling in the justification."), StringLength(2000, MinimumLength = 20, ErrorMessage = "Use 20 to 2000 characters for your justification.")]
    public string? Justification { get; set; }
    public Stock Stock { get; private set; } = null!;
    public ScreeningRule[] Rules => SampleData.Rules(Stock.Ticker);
    public int Passed => Rules.Count(rule => rule.Measured <= rule.Limit);
    public string? Feedback { get; private set; }

    public IActionResult OnGet()
    {
        if (!LoadStock()) return NotFound();
        Decision = "review";
        return Page();
    }

    public IActionResult OnPost()
    {
        if (!LoadStock()) return NotFound();
        if (Decision is not null && Decision is not "confirm" and not "override" and not "review")
            ModelState.AddModelError(nameof(Decision), "Choose one of the listed rulings.");
        if (!string.IsNullOrWhiteSpace(Justification) && Justification.Trim().Length < 20)
            ModelState.AddModelError(nameof(Justification), "Use at least 20 non-padding characters for your justification.");
        if (!ModelState.IsValid) return Page();
        var outcome = Decision switch { "confirm" => Stock.Status, "override" => "Compliant", _ => "Under review" };
        Feedback = $"Demo ruling preview: {outcome} for {Stock.Ticker}. Nothing was saved or sent to investors.";
        return Page();
    }

    private bool LoadStock()
    {
        var stock = ResultFixtures.FindStock(Ticker);
        if (stock is null) return false;
        Stock = stock;
        return true;
    }
}
