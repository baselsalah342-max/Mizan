using Mizan.Demo;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
namespace Mizan.Pages.Alerts;

public class IndexModel : PageModel
{
    public string State { get; private set; } = "Open";
    public string? Feedback { get; private set; }
    public IEnumerable<SampleAlert> Rows => AlertFixtures.All.Where(a => a.State == State);
    public IActionResult OnGet(string state = "Open")
    {
        if (!new[] { "Open", "Handled", "Dismissed" }.Contains(state)) return BadRequest();
        State = state; return Page();
    }
    public IActionResult OnPost(int id, string action)
    {
        var alert = AlertFixtures.All.FirstOrDefault(a => a.Id == id);
        if (alert is null) return NotFound();
        if (alert.State != "Open" || !new[] { "Handled", "Dismissed" }.Contains(action)) return BadRequest();
        Feedback = $"Demo preview: {alert.Ticker} would be marked {action.ToLowerInvariant()}. No alert was changed; the sample rows remain unchanged.";
        return Page();
    }
}
