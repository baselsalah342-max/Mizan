using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Investor;

public class FundingReviewModel(FundingDemoStore store) : PageModel
{
    public string MethodName { get; private set; } = "";
    public bool IsBankTransfer { get; private set; }
    public string? State { get; private set; }

    private bool Valid(string? method, string? state) =>
        method == "bank" ? ReceiptPreviewData.IsSupportedState(state) :
        method == "card" && !Request.Query.ContainsKey("state") && state is null;

    public IActionResult OnGet(string? method, string? state)
    {
        if (!Valid(method, state)) return NotFound();
        HttpContext.Session.SetString("demo", "active");
        IsBankTransfer = method == "bank";
        State = state;
        MethodName = IsBankTransfer ? "Demo bank transfer" : "Demo card";
        return Page();
    }

    public IActionResult OnPost(string? method, string? state)
    {
        if (!Valid(method, state)) return BadRequest();
        HttpContext.Session.SetString("demo", "active");
        store.Start(HttpContext.Session.Id, method!, state);
        return RedirectToPage("/Investor/FundingStatus");
    }
}
