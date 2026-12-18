using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Portfolios;

public class DetailsModel(PortfolioStore store, ILogger<DetailsModel> logger) : PageModel
{
    public PortfolioDetails? Portfolio { get; private set; }
    public bool ShowAdd { get; private set; }
    public bool Unavailable { get; private set; }
    public TransactionInput Input { get; private set; } = new();
    [TempData] public string? Feedback { get; set; }

    public async Task<IActionResult> OnGetAsync(int id, bool add, string? ticker, CancellationToken cancellationToken)
    {
        if (id <= 0) return NotFound();
        try
        {
            Portfolio = await store.DetailsAsync(AccountAccess.UserId(User), id, cancellationToken);
            if (Portfolio is null) return NotFound();

            ShowAdd = add;
            Input.RequestId = Guid.NewGuid();
            var now = DateTime.UtcNow;
            Input.TradedAt = now > Portfolio.EarliestTradeTime ? now : Portfolio.EarliestTradeTime;
            if (ticker is not null)
            {
                var stock = Portfolio.Stocks.FirstOrDefault(stock => stock.Ticker.Equals(ticker, StringComparison.OrdinalIgnoreCase));
                Input.StockId = stock?.Id;
                Input.UnitPrice = stock?.LatestPrice;
                if (stock is null) ModelState.AddModelError("Input.StockId", "Choose a listed stock.");
            }
            return Page();
        }
        catch (SqlException exception)
        {
            return StoreError(exception);
        }
    }

    public async Task<IActionResult> OnPostAsync(int id, [Bind(Prefix = "Input")] TransactionInput input, CancellationToken cancellationToken)
    {
        if (id <= 0) return NotFound();
        var investorId = AccountAccess.UserId(User);
        Input = input;
        ShowAdd = true;
        try
        {
            Portfolio = await store.DetailsAsync(investorId, id, cancellationToken);
            if (Portfolio is null) return NotFound();

            if (Input.Type is not ("BUY" or "SELL"))
                ModelState.AddModelError("Input.Type", "Choose Buy or Sell.");

            if (Input.StockId is { } stockId && !Portfolio.Stocks.Any(stock => stock.Id == stockId))
                ModelState.AddModelError("Input.StockId", "Choose a listed stock.");

            if (Input.Quantity is { } quantity && decimal.Round(quantity, 4) != quantity)
                ModelState.AddModelError("Input.Quantity", "Use up to four decimal places.");
            if (Input.UnitPrice is { } price && decimal.Round(price, 4) != price)
                ModelState.AddModelError("Input.UnitPrice", "Use up to four decimal places.");

            if (Input.RequestId is null || Input.RequestId == Guid.Empty)
                RenewRequest("Review the transaction and submit it again.");

            if (!ModelState.IsValid) return Page();

            await store.RecordAsync(investorId, id, Input.StockId!.Value, Input.Type!, Input.Quantity!.Value,
                Input.UnitPrice!.Value, Input.TradedAt!.Value, Input.RequestId!.Value, cancellationToken);
            Feedback = "Transaction recorded.";
            return RedirectToPage(new { id });
        }
        catch (SqlException exception)
        {
            if (Portfolio is null) return StoreError(exception);
            switch (exception.Number)
            {
                case 51004: ModelState.AddModelError("Input.StockId", "Choose a listed stock."); break;
                case 51008: ModelState.AddModelError("Input.Type", "Choose Buy or Sell."); break;
                case 51009: ModelState.AddModelError("", "Enter a valid quantity and unit price."); break;
                case 51010: ModelState.AddModelError("Input.TradedAt", "The trade time cannot be in the future."); break;
                case 51011: ModelState.AddModelError("Input.TradedAt", "Use a time on or after the portfolio opening and its latest trade."); break;
                case 51012: ModelState.AddModelError("Input.StockId", "This stock is Non-compliant and cannot be bought."); break;
                case 51013: ModelState.AddModelError("Input.Quantity", "You cannot sell more than you hold."); break;
                case 51021: RenewRequest("This form already recorded a different trade. Review your transaction history before submitting again."); break;
                default: return StoreError(exception);
            }
            return Page();
        }
    }

    private void RenewRequest(string message)
    {
        Input.RequestId = Guid.NewGuid();
        ModelState.Remove("Input.RequestId");
        ModelState.AddModelError("", message);
    }

    private IActionResult StoreError(SqlException exception)
    {
        if (exception.Number == 51005) return NotFound();
        if (exception.Number == 51000) return Forbid();
        logger.LogWarning("Portfolio details unavailable (SQL error {Number}).", exception.Number);
        Unavailable = true;
        Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        return Page();
    }

    public class TransactionInput
    {
        public Guid? RequestId { get; set; }
        [Required(ErrorMessage = "Choose a stock.")] public int? StockId { get; set; }
        [Required(ErrorMessage = "Choose Buy or Sell.")] public string? Type { get; set; } = "BUY";
        [Required(ErrorMessage = "Enter a quantity."), Range(typeof(decimal), "0.0001", "1000000000",
            ErrorMessage = "Enter a quantity from 0.0001 to 1,000,000,000.")]
        public decimal? Quantity { get; set; }
        [Required(ErrorMessage = "Enter a unit price."), Range(typeof(decimal), "0.01", "1000000000",
            ErrorMessage = "Enter a unit price from EGP 0.01 to 1,000,000,000.")]
        public decimal? UnitPrice { get; set; }
        [Required(ErrorMessage = "Enter the trade date and time in UTC.")]
        public DateTime? TradedAt { get; set; }
    }
}
