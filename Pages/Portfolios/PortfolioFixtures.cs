using System.Collections.Immutable;
using Mizan.Demo;

namespace Mizan.Pages.Portfolios;

public record Holding(string Ticker, decimal Quantity, decimal AveragePrice)
{
    public Stock Stock => SampleData.Stocks.Single(stock => stock.Ticker == Ticker);
    public decimal Value => Quantity * Stock.Price;
}

public record PortfolioTransaction(DateOnly Date, string Ticker, string Type, decimal Quantity, decimal UnitPrice)
{
    public Stock Stock => SampleData.Stocks.Single(stock => stock.Ticker == Ticker);
}

public record Portfolio(int Id, string Name, DateOnly Created, ImmutableArray<Holding> Holdings,
    ImmutableArray<PortfolioTransaction> Transactions)
{
    public decimal Value => Holdings.Sum(holding => holding.Value);
    public decimal CompliantPercent => Value == 0 ? 0 : Holdings.Where(holding => holding.Stock.Status == "Compliant").Sum(holding => holding.Value) / Value * 100;
    public int UnderReviewCount => Holdings.Count(holding => holding.Stock.Status == "Under review");
}

// Fictional opening positions plus recent transactions, not a complete trade ledger.
public static class PortfolioFixtures
{
    public static readonly DateOnly DemoDate = new(2026, 12, 9);
    public static ImmutableArray<Portfolio> All { get; } = [
        new(1, "Long-term growth", new(2026, 3, 14),
            [new("NDFD", 620, 44.10m), new("GZCM", 410, 70.35m), new("SPHM", 150, 122m), new("LXTL", 5600, 15.10m), new("DNRG", 2300, 9.20m)],
            [new(new(2026, 12, 8), "NDFD", "Buy", 120, 48.20m), new(new(2026, 12, 2), "GZCM", "Buy", 60, 74.85m), new(new(2026, 11, 14), "LXTL", "Buy", 1000, 15.05m)]),
        new(2, "Retirement 2040", new(2026, 6, 2),
            [new("NDFD", 1000, 44.10m), new("SPHM", 500, 122m), new("GZCM", 800, 70.35m), new("CLOG", 600, 21m), new("AMBK", 1000, 30m)],
            [new(new(2026, 12, 1), "SPHM", "Buy", 100, 131.40m), new(new(2026, 11, 10), "NDFD", "Sell", 50, 47m)]),
        new(3, "Short-term ideas", new(2026, 10, 19),
            [new("DNRG", 9500, 9.20m)],
            [new(new(2026, 10, 19), "DNRG", "Buy", 9500, 9.20m)])];

    public static Portfolio? Find(int id) => All.SingleOrDefault(portfolio => portfolio.Id == id);
}
