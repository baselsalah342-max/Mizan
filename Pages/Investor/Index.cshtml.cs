using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Investor;

public class IndexModel : PageModel
{
    public IReadOnlyList<PreviewHolding> Holdings => DashboardPreviewData.Holdings;
    public IReadOnlyList<PreviewTransaction> Transactions => DashboardPreviewData.Transactions;
    public IEnumerable<PreviewHolding> Attention => Holdings.Where(holding => holding.Stock.Status != "Compliant");
    public decimal TotalValue => Holdings.Sum(holding => holding.Value);
    public decimal ValueFor(string status) => Holdings.Where(holding => holding.Stock.Status == status).Sum(holding => holding.Value);
    public decimal CompliantPercent => Math.Round(ValueFor("Compliant") / TotalValue * 100m, 1);
    public int UnderReview => Holdings.Count(holding => holding.Stock.Status == "Under review");
    public int PortfolioCount => Holdings.Select(holding => holding.PortfolioId).Distinct().Count();
}
