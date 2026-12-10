using Mizan.Demo;

namespace Mizan.Pages.Investor;

public record PreviewHolding(string Ticker, int Quantity, int PortfolioId, string Portfolio)
{
    public Stock Stock => SampleData.Stocks.Single(stock => stock.Ticker == Ticker);
    public decimal Value => Quantity * Stock.Price;
}
public record PreviewTransaction(DateOnly Date, string Ticker, string Type, int Quantity, decimal UnitPrice, int PortfolioId, string Portfolio)
{
    public string Company => SampleData.Stocks.Single(stock => stock.Ticker == Ticker).Company;
}

// A small illustrative snapshot, independent of the portfolio editor's demo state.
public static class DashboardPreviewData
{
    public static IReadOnlyList<PreviewHolding> Holdings { get; } = Array.AsReadOnly<PreviewHolding>([
        new("NDFD", 120, 1, "Long-term growth"),
        new("GZCM", 60, 1, "Long-term growth"),
        new("LXTL", 80, 1, "Long-term growth"),
        new("SPHM", 50, 2, "Retirement 2040"),
        new("AMBK", 20, 2, "Retirement 2040"),
        new("CLOG", 40, 3, "Short-term ideas"),
        new("DNRG", 100, 3, "Short-term ideas")
    ]);
    public static IReadOnlyList<PreviewTransaction> Transactions { get; } = Array.AsReadOnly<PreviewTransaction>([
        new(new(2026, 12, 8), "NDFD", "Buy", 120, 48.20m, 1, "Long-term growth"),
        new(new(2026, 12, 2), "GZCM", "Buy", 60, 74.85m, 1, "Long-term growth"),
        new(new(2026, 11, 27), "SPHM", "Sell", 25, 131.40m, 2, "Retirement 2040")
    ]);
}
