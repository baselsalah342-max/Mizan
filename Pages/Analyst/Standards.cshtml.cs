using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;
namespace Mizan.Pages.Analyst;

public record StandardVersion(string Id, string Name, string Version, bool Active);
public class StandardsModel : PageModel
{
    public static readonly StandardVersion[] Versions = [new("2024", "AAOIFI", "2024", true), new("2021", "AAOIFI", "2021", false), new("pilot", "Pilot screen", "1", false)];
    public StandardVersion Selected { get; private set; } = Versions[0];
    [BindProperty, Required, StringLength(80)] public string StandardName { get; set; } = "";
    [BindProperty, Required, StringLength(30)] public string Version { get; set; } = "";
    [BindProperty, Required, StringLength(140)] public string Metric { get; set; } = "";
    [BindProperty, Required] public string Operator { get; set; } = "at most";
    [BindProperty, Range(0.01, 100)] public decimal? Threshold { get; set; }
    public string? Dialog { get; private set; }
    public string? Feedback { get; private set; }
    public IActionResult OnGet(string standard = "2024") => Select(standard) ? Page() : NotFound();
    public IActionResult OnPostVersion()
    {
        ModelState.Remove(nameof(Metric)); ModelState.Remove(nameof(Operator)); ModelState.Remove(nameof(Threshold));
        if (string.IsNullOrWhiteSpace(StandardName)) ModelState.AddModelError(nameof(StandardName), "Enter the standard name.");
        if (string.IsNullOrWhiteSpace(Version)) ModelState.AddModelError(nameof(Version), "Enter a version label.");
        if (ModelState.IsValid) Feedback = $"Demo preview: a new inactive {StandardName.Trim()} version {Version.Trim()} would be created. No standard was saved.";
        else Dialog = "new-version";
        return Page();
    }
    public IActionResult OnPostRule(string standard = "2024")
    {
        if (!Select(standard)) return NotFound();
        ModelState.Remove(nameof(StandardName)); ModelState.Remove(nameof(Version));
        if (string.IsNullOrWhiteSpace(Metric)) ModelState.AddModelError(nameof(Metric), "Enter a descriptive metric.");
        if (!new[] { "at most", "at least" }.Contains(Operator)) ModelState.AddModelError(nameof(Operator), "Choose a valid comparison operator.");
        if (Threshold is null) ModelState.AddModelError(nameof(Threshold), "Enter a threshold between 0.01 and 100 percent.");
        if (ModelState.IsValid) Feedback = $"Demo preview: {Metric.Trim()} {Operator} {Threshold:0.##}% would be added to {Selected.Name} v{Selected.Version}. No rule was saved.";
        else Dialog = "add-rule";
        return Page();
    }
    private bool Select(string standard)
    {
        var selected = Versions.FirstOrDefault(v => v.Id == standard);
        if (selected is null) return false;
        Selected = selected; return true;
    }
}
