using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Stocks;

public class IndexModel : PageModel
{
    [BindProperty(SupportsGet = true), StringLength(100, ErrorMessage = "Search must be 100 characters or fewer.")]
    public string? Search { get; set; }
    [BindProperty(SupportsGet = true)] public string? Sector { get; set; }
    [BindProperty(SupportsGet = true)] public string? Status { get; set; }
    [BindProperty(SupportsGet = true)] public string? Standard { get; set; } = "AAOIFI v2024";
    public IReadOnlyList<string> Sectors { get; } = SampleData.Stocks.Select(stock => stock.Sector).Distinct().Order().ToArray();
    public IReadOnlyList<string> Statuses { get; } = ["Compliant", "Under review", "Non-compliant"];
    public IReadOnlyList<Stock> Results { get; private set; } = [];

    public void OnGet()
    {
        if (!string.IsNullOrEmpty(Sector) && !Sectors.Contains(Sector))
            ModelState.AddModelError(nameof(Sector), "Choose a sector from the list.");
        if (!string.IsNullOrEmpty(Status) && !Statuses.Contains(Status))
            ModelState.AddModelError(nameof(Status), "Choose a status from the list.");
        if (Standard is not null && Standard != "AAOIFI v2024")
            ModelState.AddModelError(nameof(Standard), "Only the sample AAOIFI v2024 standard is available.");
        if (!ModelState.IsValid) return;

        var search = Search?.Trim();
        Results = SampleData.Stocks.Where(stock =>
            (string.IsNullOrEmpty(search) || stock.Ticker.Contains(search, StringComparison.OrdinalIgnoreCase)
                || stock.Company.Contains(search, StringComparison.OrdinalIgnoreCase))
            && (string.IsNullOrEmpty(Sector) || stock.Sector == Sector)
            && (string.IsNullOrEmpty(Status) || stock.Status == Status)).ToArray();
    }
}
