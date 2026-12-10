using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Stocks;

public class DetailsModel : PageModel
{
    public Stock Stock { get; private set; } = null!;
    public IReadOnlyList<ScreeningRule> Rules { get; private set; } = [];
    public IReadOnlyList<BusinessActivity> Activities { get; private set; } = [];
    public int Passed => Rules.Count(StockPreviewData.Passes);
    public string ScreeningSummary => Stock.Status switch
    {
        "Compliant" => "All sample financial rules pass and no prohibited activity is listed.",
        "Non-compliant" => "The sample ruling is non-compliant. Review financial results and business activities below.",
        _ => "The sample ruling is under review. Passing financial rules alone does not establish compliance."
    };

    public IActionResult OnGet(string? ticker)
    {
        var stock = SampleData.Stocks.FirstOrDefault(stock => string.Equals(stock.Ticker, ticker?.Trim(), StringComparison.OrdinalIgnoreCase));
        if (stock is null) return NotFound();
        Stock = stock;
        Rules = SampleData.Rules(stock.Ticker);
        Activities = StockPreviewData.Activities(stock.Ticker);
        return Page();
    }
}
