using Mizan.Demo;

namespace Mizan.Pages.Admin;

public record PreviewListing(string Ticker, string Company, string Status, decimal? Price, DateTime? AsOf);

public static class StocksFixtures
{
    public static IReadOnlyList<PreviewListing> Listings { get; } = Array.AsReadOnly(SampleData.Stocks.Select(x =>
        new PreviewListing(x.Ticker, x.Company, x.Status, x.Price, new(2026, 12, 8, 15, 30, 0))).ToArray());
    public static IReadOnlyList<string> Sources { get; } = Array.AsReadOnly(new[] { "Exchange feed", "Manual entry" });
}
