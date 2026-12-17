using Mizan.Demo;

namespace Mizan.Pages.Investor;

public record PreviewHolding(string Ticker, decimal Quantity, int PortfolioId, string Portfolio)
{
    public Stock Stock => SampleData.Stocks.Single(stock => stock.Ticker == Ticker);
    public decimal Value => Quantity * Stock.Price;
}
public record PreviewTransaction(DateOnly Date, string Ticker, string Type, decimal Quantity, decimal UnitPrice, int PortfolioId, string Portfolio)
{
    public string Company => SampleData.Stocks.Single(stock => stock.Ticker == Ticker).Company;
}

// Dashboard projections use the same fictional portfolios as the portfolio pages.
public static class DashboardPreviewData
{
    // A fictional trend shape; it does not represent historical portfolio valuations.
    public static IReadOnlyList<int> IllustrativePerformance { get; } = Array.AsReadOnly(new[] { 90, 93, 92, 96, 98, 100 });
    public static IReadOnlyList<PreviewHolding> Holdings { get; } = PortfolioFixtures.All
        .SelectMany(portfolio => portfolio.Holdings.Select(holding =>
            new PreviewHolding(holding.Ticker, holding.Quantity, portfolio.Id, portfolio.Name))).ToArray();
    public static IReadOnlyList<PreviewTransaction> Transactions { get; } = PortfolioFixtures.All
        .SelectMany(portfolio => portfolio.Transactions.Select(transaction =>
            new PreviewTransaction(transaction.Date, transaction.Ticker, transaction.Type, transaction.Quantity,
                transaction.UnitPrice, portfolio.Id, portfolio.Name)))
        .OrderByDescending(transaction => transaction.Date).Take(3).ToArray();
}
