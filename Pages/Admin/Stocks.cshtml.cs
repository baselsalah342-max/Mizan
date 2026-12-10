using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Admin;

public class StocksModel : PageModel
{
    public IReadOnlyList<PreviewListing> Listings { get; private set; } = StocksFixtures.Listings;
    public ListingInput Listing { get; set; } = new();
    public PriceInput Quote { get; set; } = new() { Ticker = "NDFD", Price = 48.20m, AsOf = new(2026, 12, 8, 15, 30, 0), Source = "Exchange feed" };
    public bool ShowAdd { get; private set; }
    public string? Feedback { get; private set; }

    public void OnGet(bool add = false) => ShowAdd = add;

    public void OnPostAdd([Bind(Prefix = "Listing")] ListingInput listing)
    {
        Listing = listing;
        ShowAdd = true;
        if (!CompaniesFixtures.Companies.Any(x => x.Name == listing.Company && x.State == "Active"))
            ModelState.AddModelError("Listing.Company", "Select a known active company.");
        if (StocksFixtures.Listings.Any(x => string.Equals(x.Ticker, listing.Ticker?.Trim(), StringComparison.OrdinalIgnoreCase)))
            ModelState.AddModelError("Listing.Ticker", "This sample ticker already exists.");
        if (!ModelState.IsValid) return;
        Listings = Listings.Append(new(listing.Ticker.Trim().ToUpperInvariant(), listing.Company, "Under review", null, null)).ToArray();
        Feedback = "Simulated listing shown below as under review with no quote. No listing or compliance result was saved; reload resets the preview.";
        ShowAdd = false;
    }

    public void OnPostPrice([Bind(Prefix = "Quote")] PriceInput quote)
    {
        Quote = quote;
        if (!StocksFixtures.Listings.Any(x => x.Ticker == quote.Ticker))
            ModelState.AddModelError("Quote.Ticker", "Select a known listing.");
        if (!StocksFixtures.Sources.Contains(quote.Source)) ModelState.AddModelError("Quote.Source", "Select a listed price source.");
        if (quote.Price.HasValue && decimal.Round(quote.Price.Value, 2) != quote.Price.Value)
            ModelState.AddModelError("Quote.Price", "Use at most two decimal places.");
        if (quote.AsOf.HasValue && (quote.AsOf.Value.Year < 2000 || quote.AsOf.Value.Year > 2100))
            ModelState.AddModelError("Quote.AsOf", "Enter a quote date between 2000 and 2100.");
        if (!ModelState.IsValid) return;
        Listings = Listings.Select(x => x.Ticker == quote.Ticker ? x with { Price = quote.Price, AsOf = quote.AsOf } : x).ToArray();
        Feedback = $"Simulated {quote.Ticker} quote from {quote.Source} shown below. No price was recorded or screening recalculated; reload resets the preview.";
    }

    public class ListingInput
    {
        [Required, StringLength(10), RegularExpression("[A-Za-z][A-Za-z0-9]{0,9}", ErrorMessage = "Use a letter followed by letters or digits, up to 10 characters.")]
        public string Ticker { get; set; } = "";
        [Required] public string Company { get; set; } = "";
    }
    public class PriceInput
    {
        [Required] public string Ticker { get; set; } = "";
        [Required, Range(typeof(decimal), "0.01", "999999999.99", ErrorMessage = "Enter a positive price from 0.01 to 999,999,999.99 EGP.")]
        public decimal? Price { get; set; }
        [Required] public DateTime? AsOf { get; set; }
        [Required] public string Source { get; set; } = "";
    }
}
