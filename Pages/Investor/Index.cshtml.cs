using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Investor;

public class IndexModel(PortfolioStore store, ILogger<IndexModel> logger) : PageModel
{
    public PortfolioDashboard? Dashboard { get; private set; }
    public decimal TotalValue => Dashboard?.Statuses.Sum(status => status.Value) ?? 0;
    public decimal PricedCost => Dashboard?.Statuses.Sum(status => status.PricedCost) ?? 0;
    public decimal? CompliantPercent => TotalValue == 0 ? null :
        Dashboard!.Statuses.Where(status => status.Status == "Compliant").Sum(status => status.Value) / TotalValue * 100;

    public async Task<IActionResult> OnGetAsync(CancellationToken cancellationToken)
    {
        try
        {
            Dashboard = await store.DashboardAsync(AccountAccess.UserId(User), cancellationToken);
            return Page();
        }
        catch (SqlException exception) when (exception.Number == 51000)
        {
            return Forbid();
        }
        catch (SqlException exception)
        {
            logger.LogWarning("Investor dashboard unavailable (SQL error {Number}).", exception.Number);
            Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
            return Page();
        }
    }
}
