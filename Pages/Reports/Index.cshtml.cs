using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
namespace Mizan.Pages.Reports;

public record PreviousReport(int Id, string Type, string Scope, string Target, string Generated);
public class IndexModel : PageModel
{
    public static readonly PreviousReport[] Previous = [new(1, "Compliance summary", "Portfolio", "1", "8 Dec 2026"), new(2, "Stock detail", "Stock", "NDFD", "2 Dec 2026"), new(3, "Compliance summary", "Portfolio", "2", "27 Nov 2026")];
    [BindProperty, Required] public string Type { get; set; } = "Compliance summary";
    [BindProperty, Required] public string Scope { get; set; } = "Portfolio";
    [BindProperty, Required] public string Target { get; set; } = "1";
    [BindProperty, Required] public string Include { get; set; } = "Rules and activities";
    public string? Feedback { get; private set; }
    public void OnGet(string scope = "Portfolio", string? target = null)
    {
        Scope = ReportScope.Scopes.Contains(scope) ? scope : "Portfolio";
        Target = ReportScope.IsValid(Scope, target) ? target! : ReportScope.Targets(Scope)[0].Id;
    }
    public IActionResult OnPost()
    {
        if (Request.Form["Scope"].Count != 1 || !ReportScope.IsValid(Scope, Target)) ModelState.AddModelError(nameof(Target), "Choose exactly one valid scope and a matching sample target.");
        if (!ReportScope.Types.Contains(Type)) ModelState.AddModelError(nameof(Type), "Choose an available report type.");
        if (!new[] { "Rules and activities", "Summary only" }.Contains(Include)) ModelState.AddModelError(nameof(Include), "Choose an available report content option.");
        if (ModelState.IsValid) Feedback = $"Demo report preview: {Type} for {ReportScope.Targets(Scope).Single(t => t.Id == Target).Name}. No report was generated or stored.";
        return Page();
    }
    public IActionResult OnPostDownload(int id)
    {
        var report = Previous.FirstOrDefault(r => r.Id == id);
        if (report is null) return NotFound();
        ModelState.Clear(); Scope = report.Scope; Target = report.Target;
        Feedback = $"Demo download preview: {report.Type} for {ReportScope.Targets(Scope).Single(t => t.Id == Target).Name}. The sample has no real report file.";
        return Page();
    }
}
