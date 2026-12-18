using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Portfolios;

public class IndexModel(PortfolioStore store, ILogger<IndexModel> logger) : PageModel
{
    public IReadOnlyList<PortfolioSummary> Portfolios { get; private set; } = [];
    public bool ShowCreate { get; private set; }
    public bool Unavailable { get; private set; }

    [BindProperty(SupportsGet = true), StringLength(16)] public string? Ticker { get; set; }
    [TempData] public string? Feedback { get; set; }

    [BindProperty, Required(ErrorMessage = "Enter a portfolio name."),
     StringLength(80, MinimumLength = 2, ErrorMessage = "Use 2–80 characters for the name.")]
    public string? Name { get; set; }

    public async Task<IActionResult> OnGetAsync(bool create, CancellationToken cancellationToken)
    {
        ShowCreate = create;
        return await LoadAsync(cancellationToken);
    }

    public async Task<IActionResult> OnPostCreateAsync(CancellationToken cancellationToken)
    {
        ShowCreate = true;
        var name = Name?.Trim();
        if (name?.Length < 2) ModelState.AddModelError(nameof(Name), "Enter at least two non-space characters.");
        if (!ModelState.IsValid) return await LoadAsync(cancellationToken);

        try
        {
            var id = await store.CreateAsync(AccountAccess.UserId(User), name!, cancellationToken);
            Feedback = "Portfolio created.";
            return RedirectToPage("Details", new { id, add = Ticker is not null, ticker = Ticker });
        }
        catch (SqlException exception) when (exception.Number is 51006 or 51007)
        {
            ModelState.AddModelError(nameof(Name), exception.Number == 51007
                ? "You already have a portfolio with that name."
                : "Use 2–80 characters for the name.");
            return await LoadAsync(cancellationToken);
        }
        catch (SqlException exception)
        {
            return StoreError(exception);
        }
    }

    private async Task<IActionResult> LoadAsync(CancellationToken cancellationToken)
    {
        try
        {
            Portfolios = await store.ListAsync(AccountAccess.UserId(User), cancellationToken);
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
        logger.LogWarning("Portfolio list unavailable (SQL error {Number}).", exception.Number);
        Unavailable = true;
        Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        return Page();
    }
}
