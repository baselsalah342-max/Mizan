using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Investor;

public class WalletModel(FundingDemoStore store) : PageModel
{
    public FundingDemo? Funding { get; private set; }
    public int Available => WalletPreviewData.AvailableCredits + (Funding?.Outcome == "Confirmed" ? ReceiptPreviewData.Amount : 0);
    public int Pending => Funding?.Outcome is "Confirmed" or "Failed" ? 0 : WalletPreviewData.PendingCredits;
    public void OnGet()
    {
        HttpContext.Session.SetString("demo", "active");
        Funding = store.Get(HttpContext.Session.Id);
    }
}
