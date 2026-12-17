using Mizan.Demo;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Investor;

public class IndexModel : PageModel
{
    public IReadOnlyList<PreviewHolding> Holdings => DashboardPreviewData.Holdings;
    public IReadOnlyList<PreviewTransaction> Transactions => DashboardPreviewData.Transactions;
    public IEnumerable<PreviewHolding> Attention => Holdings.Where(holding => holding.Stock.Status != "Compliant");
    public decimal TotalValue => Holdings.Sum(holding => holding.Value);
    public decimal CostBasis => PortfolioFixtures.All.SelectMany(portfolio => portfolio.Holdings)
        .Sum(holding => holding.Quantity * holding.AveragePrice);
    public decimal UnrealizedReturn => TotalValue - CostBasis;
    public decimal UnrealizedPercent => CostBasis == 0 ? 0 : UnrealizedReturn / CostBasis * 100m;
    public int CountFor(string status) => Holdings.Count(holding => holding.Stock.Status == status);
    public IReadOnlyList<Stock> DemoStocks => SampleData.Stocks.Where(stock => stock.Ticker is "NDFD" or "GZCM").ToArray();
    public IReadOnlyList<int> IllustrativePerformance => DashboardPreviewData.IllustrativePerformance;
    public decimal ValueFor(string status) => Holdings.Where(holding => holding.Stock.Status == status).Sum(holding => holding.Value);
    public decimal PercentFor(string status) => TotalValue == 0 ? 0 : ValueFor(status) / TotalValue * 100m;
    public decimal CompliantPercent => Math.Round(PercentFor("Compliant"), 1);
    public int OpenAlerts => AlertFixtures.All.Count(alert => alert.State == "Open");
    public int UnderReview => Holdings.Count(holding => holding.Stock.Status == "Under review");
    public int PortfolioCount => Holdings.Select(holding => holding.PortfolioId).Distinct().Count();
}
