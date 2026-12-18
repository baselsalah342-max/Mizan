using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Admin;

public class StocksModel(StaffStore store, ILogger<StocksModel> logger) : StaffPageModel(store, logger)
{
    public IReadOnlyList<StaffRow> Listings { get; private set; } = [];
    public IReadOnlyList<StaffRow> Companies { get; private set; } = [];
    public IReadOnlyList<StaffRow> History { get; private set; } = [];
    public bool ShowAdd { get; private set; }
    public int? StockId { get; private set; }
    public ListingInput Listing { get; private set; } = new();
    public QuoteInput Quote { get; private set; } = new();

    public Task<IActionResult> OnGetAsync(bool add, int? stockId)
    {
        ShowAdd = add;
        StockId = stockId;
        Quote.StockId = stockId;
        Quote.AsOf = DateTime.UtcNow;
        return LoadAsync(RefreshAsync);
    }

    public Task<IActionResult> OnPostAddAsync([Bind(Prefix = "Listing")] ListingInput listing)
    {
        Listing = listing;
        ShowAdd = true;
        return SaveAsync("AdminAddStock", RefreshAsync, () => Saved("Listing added."),
            Id("@CompanyId", listing.CompanyId), Text("@Ticker", listing.Ticker, 16));
    }

    public Task<IActionResult> OnPostPriceAsync([Bind(Prefix = "Quote")] QuoteInput quote)
    {
        Quote = quote;
        if (quote.Price.HasValue && decimal.Round(quote.Price.Value, 2) != quote.Price)
            ModelState.AddModelError("Quote.Price", "Use at most two decimal places.");
        return SaveAsync("AdminAddQuote", RefreshAsync, () => Saved("Quote recorded."),
            Id("@StockId", quote.StockId), Number("@Price", quote.Price), Timestamp("@AsOf", quote.AsOf),
            Text("@Source", quote.Source, 100));
    }

    private async Task RefreshAsync()
    {
        var result = await ReadAsync("AdminStocks", Id("@StockId", StockId));
        Listings = result[0];
        History = StockId.HasValue ? result[1] : [];
        Companies = result[2];
    }

    private IActionResult Saved(string message)
    {
        Feedback = message;
        return RedirectToPage();
    }

    public class ListingInput
    {
        [Required, RegularExpression("^[A-Za-z][A-Za-z0-9]{0,9}$")] public string? Ticker { get; set; }
        [Required] public int? CompanyId { get; set; }
    }

    public class QuoteInput
    {
        [Required] public int? StockId { get; set; }
        [Required, Range(typeof(decimal), "0.01", "999999999.99")] public decimal? Price { get; set; }
        [Required] public DateTime? AsOf { get; set; }
        [Required, StringLength(100)] public string? Source { get; set; }
    }
}
