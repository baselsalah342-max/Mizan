using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Investor;

public class FundingStatusModel(FundingDemoStore store) : PageModel
{
    public FundingDemo Funding { get; private set; } = null!;
    public IActionResult OnGet()
    {
        var funding = store.Get(HttpContext.Session.Id);
        if (funding is null) return NotFound();
        Funding = funding;
        return Page();
    }
    public IActionResult OnPostTransition(string? outcome)
    {
        if (outcome is not ("Confirmed" or "Failed")) return BadRequest();
        if (!store.Transition(HttpContext.Session.Id, outcome)) return StatusCode(409);
        return RedirectToPage();
    }
}
