using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Stocks;

public class DetailsModel : PageModel
{
    public Stock Stock { get; private set; } = null!;
    public IReadOnlyList<ScreeningRule> Rules { get; private set; } = [];
    public IReadOnlyList<CompanyActivity> Activities { get; private set; } = [];
    public string StatementSummary => StatementFixtures.Rows.FirstOrDefault(statement => statement.Ticker == Stock.Ticker && statement.IsCurrent) is { } statement
        ? $"FY{statement.PeriodEnd.Year} statement (version {statement.Version})"
        : "illustrative financial inputs (no statement fixture is included)";
    public int Passed => Rules.Count(StockPreviewData.Passes);
    public string ScreeningSummary => Stock.Status switch
    {
        "Compliant" => "All sample financial rules pass and no prohibited activity is listed.",
        "Non-compliant" => "The sample ruling is non-compliant. Review financial results and business activities below.",
        _ => "The sample ruling is under review. Passing financial rules alone does not establish compliance."
    };

    public string Range { get; private set; } = "1M";
    public DemoPriceChart? Chart { get; private set; }

    public IActionResult OnGet(string? ticker, string? range)
    {
        var stock = SampleData.Stocks.FirstOrDefault(stock => string.Equals(stock.Ticker, ticker?.Trim(), StringComparison.OrdinalIgnoreCase));
        if (stock is null) return NotFound();
        if (Request.Query.ContainsKey("range") && !PriceChartData.Ranges.Contains(range)) return BadRequest();
        Range = range ?? "1M";
        Stock = stock;
        if (PriceChartData.Supported(stock.Ticker)) Chart = PriceChartData.Create(stock.Ticker, Range);
        Rules = SampleData.Rules(stock.Ticker);
        Activities = StockPreviewData.Activities(stock.Ticker);
        return Page();
    }
}
