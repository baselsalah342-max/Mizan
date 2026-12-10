using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Analyst;

public class ManualModel : PageModel
{
    [BindProperty(SupportsGet = true)]
    public string? Ticker { get; set; } = "CLOG";
    [BindProperty, Required(ErrorMessage = "Choose a standard.")]
    public string? StandardId { get; set; } = ResultFixtures.StandardId;
    [BindProperty, Required(ErrorMessage = "Choose a financial statement.")]
    public string? StatementId { get; set; }
    public Stock? Stock => ResultFixtures.FindStock(Ticker);
    public IEnumerable<Stock> Stocks => SampleData.Stocks.Where(stock => ResultFixtures.ReviewTickers.Contains(stock.Ticker));
    public IEnumerable<ManualStatement> Statements => ResultFixtures.Statements.Where(statement => statement.Ticker == Ticker);
    public string? Feedback { get; private set; }

    public void OnGet()
    {
        ValidateStock();
        StatementId = Statements.FirstOrDefault()?.Id;
    }

    public void OnPost()
    {
        ValidateStock();
        if (StandardId != ResultFixtures.StandardId)
            ModelState.AddModelError(nameof(StandardId), "Choose the active demo standard, AAOIFI v2024.");
        if (!Statements.Any(statement => statement.Id == StatementId))
            ModelState.AddModelError(nameof(StatementId), "Choose a listed financial statement belonging to the selected stock.");
        if (!ModelState.IsValid) return;
        Feedback = $"Simulated screening outcome: {Stock!.Status} for {Stock.Ticker}, using {ResultFixtures.Standard} and {Statements.Single(statement => statement.Id == StatementId).Label}. No screening was executed or saved.";
    }

    private void ValidateStock()
    {
        if (Stock is null) ModelState.AddModelError(nameof(Ticker), "Choose a listed demo stock.");
    }
}
