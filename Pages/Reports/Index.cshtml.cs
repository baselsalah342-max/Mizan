using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Reports;

[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
public class IndexModel(InvestorReportStore store, ILogger<IndexModel> logger) : PageModel
{
    public ReportChoices? Choices { get; private set; }
    [BindProperty, Required] public string Type { get; set; } = "Compliance summary";
    [BindProperty, Required] public string Scope { get; set; } = "Portfolio";
    [BindProperty, Required] public string? Target { get; set; }
    [BindProperty, Required] public string Include { get; set; } = "Rules and activities";
    [BindProperty] public Guid? RequestId { get; set; }

    public async Task<IActionResult> OnGetAsync(string scope = "Portfolio", int? target = null, string? ticker = null,
        CancellationToken cancellationToken = default)
    {
        if (!ModelState.IsValid || !ReportScope.Scopes.Contains(scope) || target is <= 0
            || (ticker is not null && (scope != "Stock" || target.HasValue))) return BadRequest();

        Scope = scope;
        RequestId = Guid.NewGuid();
        var result = await LoadAsync(cancellationToken);
        if (Choices is null) return result;

        var available = Choices.Targets[Scope];
        var selected = ticker is not null ? available.SingleOrDefault(item => item.Ticker?.Equals(ticker, StringComparison.OrdinalIgnoreCase) == true)
            : target.HasValue ? available.SingleOrDefault(item => item.Id == target) : available.FirstOrDefault();

        if (selected is null && (target.HasValue || ticker is not null)) return NotFound();
        Target = selected is null ? null : ReportScope.Selection(Scope, selected.Id);
        return result;
    }

    public async Task<IActionResult> OnPostAsync(CancellationToken cancellationToken)
    {
        if (Request.Form["Scope"].Count != 1 || !ReportScope.Scopes.Contains(Scope))
            ModelState.AddModelError(nameof(Scope), "Choose exactly one report scope.");
        var validTarget = ReportScope.TryGetTarget(Scope, Target, out var target);
        if (Request.Form["Target"].Count != 1 || !validTarget)
            ModelState.AddModelError(nameof(Target), "Choose one target that matches the report scope.");
        if (!ReportScope.Types.Contains(Type))
            ModelState.AddModelError(nameof(Type), "Choose a listed report type.");
        if (!ReportScope.IncludeOptions.Contains(Include))
            ModelState.AddModelError(nameof(Include), "Choose a listed content option.");
        if (RequestId is null || RequestId == Guid.Empty)
            RenewRequest("Review the report options and submit the form again.");

        if (!ModelState.IsValid) return await LoadAsync(cancellationToken);

        try
        {
            var id = await store.CreateAsync(AccountAccess.UserId(User), Scope, target, Type, Include,
                RequestId!.Value, cancellationToken);
            return RedirectToPage("Document", new { id });
        }
        catch (SqlException exception) when (exception.Number == 51021)
        {
            RenewRequest("This form already created a report with different options. Check the report history before submitting again.");
            return await LoadAsync(cancellationToken);
        }
        catch (SqlException exception)
        {
            return StoreError(exception);
        }
    }

    private void RenewRequest(string message)
    {
        RequestId = Guid.NewGuid();
        ModelState.Remove(nameof(RequestId));
        ModelState.AddModelError("", message);
    }

    private async Task<IActionResult> LoadAsync(CancellationToken cancellationToken)
    {
        try
        {
            Choices = await store.LoadAsync(AccountAccess.UserId(User), cancellationToken);
            return Page();
        }
        catch (SqlException exception)
        {
            return StoreError(exception);
        }
    }

    private IActionResult StoreError(SqlException exception)
    {
        if (exception.Number == 51000) return Forbid();
        if (exception.Number is 51004 or 51005 or 51019) return NotFound();
        logger.LogWarning("Investor reports unavailable (SQL error {Number}).", exception.Number);
        Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        return Page();
    }
}
