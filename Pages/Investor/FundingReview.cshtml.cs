using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Investor;

public class FundingReviewModel : PageModel
{
    public string MethodName { get; private set; } = "";
    public bool IsBankTransfer { get; private set; }
    public string? State { get; private set; }

    public IActionResult OnGet(string? method, string? state)
    {
        if (method is not ("card" or "bank")) return NotFound();
        if (method == "bank" && !ReceiptPreviewData.IsSupportedState(state)) return NotFound();
        if (method == "card" && Request.Query.ContainsKey("state")) return NotFound();
        IsBankTransfer = method == "bank";
        State = state;
        MethodName = IsBankTransfer ? "Demo bank transfer" : "Demo card";
        return Page();
    }
}
