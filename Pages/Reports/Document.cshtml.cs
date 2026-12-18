using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages.Reports;

[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
public class DocumentModel(InvestorReportStore store, ILogger<DocumentModel> logger) : PageModel
{
    public ReportDocument? Report { get; private set; }
    public DateTime RetrievedAt { get; private set; }
    public bool Downloading { get; private set; }

    public Task<IActionResult> OnGetAsync(int id, CancellationToken cancellationToken) =>
        ShowAsync(id, false, cancellationToken);

    public Task<IActionResult> OnGetDownloadAsync(int id, CancellationToken cancellationToken) =>
        ShowAsync(id, true, cancellationToken);

    private async Task<IActionResult> ShowAsync(int id, bool download, CancellationToken cancellationToken)
    {
        if (id <= 0) return NotFound();
        try
        {
            Report = await store.DocumentAsync(AccountAccess.UserId(User), id, cancellationToken);
            if (Report is null) return NotFound();
            RetrievedAt = DateTime.UtcNow;
            Downloading = download;
            if (download) Response.Headers.ContentDisposition = $"attachment; filename=\"mizan-report-{id}.html\"";
            return Page();
        }
        catch (SqlException exception) when (exception.Number is 51005 or 51020)
        {
            return NotFound();
        }
        catch (SqlException exception) when (exception.Number == 51000)
        {
            return Forbid();
        }
        catch (SqlException exception)
        {
            logger.LogWarning("Report rendering unavailable (SQL error {Number}).", exception.Number);
            return StatusCode(StatusCodes.Status503ServiceUnavailable, "The report is temporarily unavailable. Try again later.");
        }
    }
}
