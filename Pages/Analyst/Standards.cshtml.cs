using System.ComponentModel.DataAnnotations;
using System.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Analyst;

public class StandardsModel(StaffStore store, ILogger<StandardsModel> logger) : StaffPageModel(store, logger)
{
    public StandardsView? Standards { get; private set; }
    public IReadOnlyList<StaffRow> Metrics { get; private set; } = [];
    [BindProperty(SupportsGet = true)] public int? StandardId { get; set; }

    public Task<IActionResult> OnGetAsync() => LoadAsync(RefreshAsync);

    public Task<IActionResult> OnPostVersionAsync([Required, StringLength(80)] string? name,
        [Required, StringLength(30)] string? version)
    {
        var added = Output("@StandardId");
        return SaveAsync("ScholarNewStandard", RefreshAsync, () => Saved("Draft version created.", (int)added.Value),
            Text("@Name", name, 80), Text("@Version", version, 30), added);
    }

    public Task<IActionResult> OnPostRuleAsync([Required] int? metricId, string? comparison, [Required] decimal? threshold)
    {
        if (StandardId is not > 0 || comparison is not ("<=" or ">=" or "<" or ">" or "=") || threshold is not >= 0)
            ModelState.AddModelError("", "Choose a standard, metric and comparison with a nonnegative threshold.");
        return SaveAsync("ScholarAddRule", RefreshAsync, () => Saved("Rule added.", StandardId),
            Id("@StandardId", StandardId), Id("@MetricId", metricId),
            new SqlParameter("@Operator", SqlDbType.VarChar, 2) { Value = (object?)comparison ?? DBNull.Value },
            Number("@Threshold", threshold));
    }

    public Task<IActionResult> OnPostActivateAsync()
    {
        if (StandardId is not > 0) return Task.FromResult<IActionResult>(BadRequest());
        return SaveAsync("ScholarActivateStandard", RefreshAsync, () => Saved("Standard published.", StandardId), Id("@StandardId", StandardId));
    }

    private IActionResult Saved(string message, int? standardId)
    {
        Feedback = message;
        return RedirectToPage(new { standardId });
    }

    private async Task RefreshAsync()
    {
        var result = await ReadAsync("StaffStandards", Id("@StandardId", StandardId));
        Standards = new(result[0], result[1], result[2]);
        Metrics = (await ReadAsync("StaffWorkbench"))[4];
    }
}
