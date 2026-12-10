using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Analyst;

public class QueueModel : PageModel
{
    [BindProperty(SupportsGet = true), StringLength(100)]
    public string? Search { get; set; }
    [BindProperty(SupportsGet = true)]
    public string? FailedRule { get; set; }
    [BindProperty(SupportsGet = true)]
    public string? Waiting { get; set; }
    public IReadOnlyList<Stock> Rows { get; private set; } = [];
    public string[] RuleNames => SampleData.Rules("CLOG").Select(rule => rule.Name).ToArray();
    public int TotalWaiting => SampleData.Stocks.Count(stock => SampleData.Rules(stock.Ticker).Any(rule => rule.Measured > rule.Limit));

    public void OnGet()
    {
        if (!string.IsNullOrEmpty(FailedRule) && !RuleNames.Contains(FailedRule))
            ModelState.AddModelError(nameof(FailedRule), "Choose a listed failed rule.");
        if (!string.IsNullOrEmpty(Waiting) && Waiting is not "week" and not "older")
            ModelState.AddModelError(nameof(Waiting), "Choose a listed waiting period.");
        if (!ModelState.IsValid) return;
        Rows = SampleData.Stocks.Where(stock => SampleData.Rules(stock.Ticker).Any(rule => rule.Measured > rule.Limit))
            .Where(stock => string.IsNullOrWhiteSpace(Search) || stock.Ticker.Contains(Search.Trim(), StringComparison.OrdinalIgnoreCase)
                || stock.Company.Contains(Search.Trim(), StringComparison.OrdinalIgnoreCase))
            .Where(stock => string.IsNullOrEmpty(FailedRule) || SampleData.Rules(stock.Ticker).Any(rule => rule.Name == FailedRule && rule.Measured > rule.Limit))
            .Where(stock => Waiting switch { "week" => ResultFixtures.WaitingDays <= 7, "older" => ResultFixtures.WaitingDays > 7, _ => true }).ToArray();
    }
}
