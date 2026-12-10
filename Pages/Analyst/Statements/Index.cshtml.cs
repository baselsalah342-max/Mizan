using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Analyst.Statements;

public class IndexModel : PageModel
{
    [BindProperty(SupportsGet = true)] public string? Company { get; set; }
    [BindProperty(SupportsGet = true)] public string? Statement { get; set; }
    public IReadOnlyList<DemoStatement> Rows { get; private set; } = [];
    public DemoStatement? Selected { get; private set; }

    public void OnGet()
    {
        if (!string.IsNullOrEmpty(Company) && !SampleData.Stocks.Any(stock => stock.Ticker == Company))
            ModelState.AddModelError(nameof(Company), "Select a listed company or All companies.");
        Rows = ModelState.IsValid ? StatementFixtures.Rows.Where(row => string.IsNullOrEmpty(Company) || row.Ticker == Company).ToArray() : [];
        if (string.IsNullOrEmpty(Statement)) return;
        Selected = Rows.FirstOrDefault(row => row.Id == Statement);
        if (Selected is null) ModelState.AddModelError(nameof(Statement), "Select a statement belonging to the chosen company.");
    }
}
