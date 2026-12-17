using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Investor;

public class UploadReceiptModel : PageModel
{
    public bool IsUnreadable { get; private set; }

    public IActionResult OnGet(string? state)
    {
        if (Request.Query.ContainsKey("state") && state != "unreadable") return NotFound();
        IsUnreadable = state == "unreadable";
        return Page();
    }
}
