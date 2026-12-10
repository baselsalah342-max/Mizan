using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
namespace Mizan.Pages.Alerts;
public record SampleAlert(int Id, string Ticker, int PortfolioId, string Portfolio, string Before, string After, string Raised, string State);
public class IndexModel : PageModel
{
    public static readonly SampleAlert[] All = [
        new(1,"LXTL",1,"Long-term growth","Compliant","Under review","8 Dec 2026","Open"),
        new(2,"CLOG",2,"Retirement 2040","Compliant","Non-compliant","3 Dec 2026","Open"),
        new(3,"AMBK",2,"Retirement 2040","Under review","Non-compliant","28 Nov 2026","Open"),
        new(4,"GZCM",1,"Long-term growth","Under review","Compliant","20 Nov 2026","Handled"),
        new(5,"SPHM",2,"Retirement 2040","Under review","Compliant","18 Nov 2026","Dismissed")];
    public string State { get; private set; } = "Open";
    public string? Feedback { get; private set; }
    public IEnumerable<SampleAlert> Rows => All.Where(a => a.State == State);
    public IActionResult OnGet(string state = "Open")
    {
        if (!new[]{"Open","Handled","Dismissed"}.Contains(state)) return BadRequest();
        State = state; return Page();
    }
    public IActionResult OnPost(int id, string action)
    {
        var alert = All.FirstOrDefault(a => a.Id == id);
        if (alert is null) return NotFound();
        if (alert.State != "Open" || !new[]{"Handled","Dismissed"}.Contains(action)) return BadRequest();
        Feedback = $"Demo preview: {alert.Ticker} would be marked {action.ToLowerInvariant()}. No alert was changed; the sample rows remain unchanged.";
        return Page();
    }
}
