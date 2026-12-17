using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Investor;

public class ReceiptDetailsModel : PageModel
{
    public string State { get; private set; } = "";
    public bool IsCorrected => State == "corrected";

    public IActionResult OnGet(string? state)
    {
        if (!ReceiptPreviewData.IsSupportedState(state)) return NotFound();
        State = state!;
        return Page();
    }
}
