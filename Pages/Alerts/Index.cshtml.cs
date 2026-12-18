using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Alerts;

[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
public class IndexModel(InvestorAlertStore store, ILogger<IndexModel> logger) : PageModel
{
    public static IReadOnlyList<(string Key, string Name)> Tabs { get; } =
        [("open", "Open"), ("handled", "Handled"), ("dismissed", "Dismissed"), ("archived", "Archived")];

    public string State { get; private set; } = "open";
    public InvestorAlerts? Alerts { get; private set; }
    [TempData] public string? Feedback { get; set; }

    public async Task<IActionResult> OnGetAsync(string? state, CancellationToken cancellationToken)
    {
        State = state?.ToLowerInvariant() ?? "open";
        if (!Tabs.Any(tab => tab.Key == State)) return BadRequest();
        try
        {
            Alerts = await store.LoadAsync(AccountAccess.UserId(User), State, cancellationToken);
            return Page();
        }
        catch (SqlException exception)
        {
            return StoreError(exception);
        }
    }

    public async Task<IActionResult> OnPostAsync(int id, string? action, CancellationToken cancellationToken)
    {
        var state = action?.ToLowerInvariant();
        if (id <= 0 || state is not ("handled" or "dismissed")) return BadRequest();
        try
        {
            await store.SetStateAsync(AccountAccess.UserId(User), id, state, cancellationToken);
            Feedback = state == "handled" ? "Alert marked handled." : "Alert dismissed.";
            return RedirectToPage(new { state });
        }
        catch (SqlException exception)
        {
            return StoreError(exception);
        }
    }

    private IActionResult StoreError(SqlException exception)
    {
        if (exception.Number == 51000) return Forbid();
        if (exception.Number == 51015) return NotFound();
        if (exception.Number == 51014) return BadRequest();
        logger.LogWarning("Investor alerts unavailable (SQL error {Number}).", exception.Number);
        Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        return Page();
    }
}
