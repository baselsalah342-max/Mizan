using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Investor;

public class FundingReviewModel : PageModel
{
    public string MethodName { get; private set; } = "";
    public bool IsBankTransfer { get; private set; }

    public IActionResult OnGet(string? method)
    {
        if (method is not ("card" or "bank")) return NotFound();
        IsBankTransfer = method == "bank";
        MethodName = IsBankTransfer ? "Demo bank transfer" : "Demo card";
        return Page();
    }
}
