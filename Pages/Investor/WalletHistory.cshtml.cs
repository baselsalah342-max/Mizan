using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Investor;

public class WalletHistoryModel(FundingDemoStore store) : PageModel
{
    public FundingDemo? Funding { get; private set; }

    public void OnGet() => Funding = store.Get(HttpContext.Session.Id);
}
