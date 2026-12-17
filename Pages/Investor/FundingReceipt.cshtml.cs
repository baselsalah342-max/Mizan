using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Investor;

public class FundingReceiptModel(FundingDemoStore store) : PageModel
{
    public FundingDemo Funding { get; private set; } = null!;

    public IActionResult OnGet(string? id)
    {
        var funding = store.Get(HttpContext.Session.Id);
        if (id != ReceiptPreviewData.Reference || funding is null) return NotFound();
        Funding = funding;
        return Page();
    }
}
