using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Portfolios;

public class DetailsModel : PageModel
{
    public Portfolio Portfolio { get; private set; } = null!;
    public bool ShowAdd { get; private set; }
    public string? Feedback { get; private set; }
    public string MaximumDate => PortfolioFixtures.DemoDate.ToString("yyyy-MM-dd");
    [BindProperty] public TransactionInput Input { get; set; } = new();

    public IActionResult OnGet(int id, bool add = false, string? ticker = null)
    {
        var portfolio = PortfolioFixtures.Find(id);
        if (portfolio is null) return NotFound();
        Portfolio = portfolio;
        ShowAdd = add;
        var stock = ticker is null ? SampleData.Stocks[0] : SampleData.Stocks.SingleOrDefault(stock => stock.Ticker == ticker);
        Input.Ticker = ticker ?? stock!.Ticker;
        Input.UnitPrice = stock?.Price;
        if (stock is null)
        {
            ModelState.AddModelError("Input.Ticker", "Choose a stock from the sample list.");
            ShowAdd = true;
        }
        return Page();
    }

    public IActionResult OnPost(int id)
    {
        var portfolio = PortfolioFixtures.Find(id);
        if (portfolio is null) return NotFound();
        Portfolio = portfolio;
        ShowAdd = true;
        if (!SampleData.Stocks.Any(stock => stock.Ticker == Input.Ticker))
            ModelState.AddModelError("Input.Ticker", "Choose a stock from the sample list.");
        if (Input.Type is not ("Buy" or "Sell"))
            ModelState.AddModelError("Input.Type", "Choose Buy or Sell.");
        if (Input.Date > PortfolioFixtures.DemoDate)
            ModelState.AddModelError("Input.Date", "Use a date on or before the demo date, 9 Dec 2026.");
        if (Input.Date < Portfolio.Created)
            ModelState.AddModelError("Input.Date", "The date must be on or after this portfolio was created.");
        if (Input.Type == "Sell" && Input.Quantity > (Portfolio.Holdings.SingleOrDefault(holding => holding.Ticker == Input.Ticker)?.Quantity ?? 0))
            ModelState.AddModelError("Input.Quantity", "You cannot sell more shares than this sample portfolio holds.");
        if (!ModelState.IsValid) return Page();
        Feedback = $"Demo preview: {Input.Type} {Input.Quantity:N2} shares of {Input.Ticker} at EGP {Input.UnitPrice:N2} on {Input.Date:d MMM yyyy}. No transaction was saved; sample holdings are unchanged.";
        ShowAdd = false;
        return Page();
    }

    public class TransactionInput
    {
        [Required(ErrorMessage = "Choose a stock.")] public string? Ticker { get; set; }
        [Required(ErrorMessage = "Choose Buy or Sell.")] public string? Type { get; set; } = "Buy";
        [Required(ErrorMessage = "Enter a quantity."), Range(typeof(decimal), "0.000001", "1000000000", ErrorMessage = "Quantity must be positive and at most 1,000,000,000.")]
        public decimal? Quantity { get; set; }
        [Required(ErrorMessage = "Enter a unit price."), Range(typeof(decimal), "0.01", "1000000000", ErrorMessage = "Unit price must be at least EGP 0.01 and at most 1,000,000,000.")]
        public decimal? UnitPrice { get; set; }
        [Required(ErrorMessage = "Choose a date."), DataType(DataType.Date)]
        public DateOnly? Date { get; set; } = PortfolioFixtures.DemoDate;
    }
}
