using Microsoft.AspNetCore.Mvc;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Analyst;

public class QueueModel(StaffStore store, ILogger<QueueModel> logger) : StaffPageModel(store, logger)
{
    [BindProperty(SupportsGet = true)] public string? Search { get; set; }
    [BindProperty(SupportsGet = true)] public bool FailedOnly { get; set; }
    [BindProperty(SupportsGet = true)] public bool WaitingOnly { get; set; } = true;
    public IReadOnlyList<StaffRow> Rows { get; private set; } = [];
    [BindProperty(SupportsGet = true)] public int? FailedMetricId { get; set; }
    [BindProperty(SupportsGet = true)] public string? WaitingBand { get; set; }
    public IReadOnlyList<StaffRow> Metrics { get; private set; } = [];
    public IReadOnlyList<StaffRow> Standards { get; private set; } = [];
    public int RulingsThisWeek { get; private set; }

    public Task<IActionResult> OnGetAsync()
    {
        if (!ModelState.IsValid || Search?.Length > 150 || WaitingBand is not (null or "week" or "older")) return Task.FromResult<IActionResult>(BadRequest());
        return LoadAsync(async () =>
        {
            var result = await ReadAsync("StaffReviewQueue", Text("@Search", Search ?? "", 150),
                Flag("@FailedOnly", FailedOnly), Flag("@WaitingOnly", WaitingOnly), Id("@FailedMetricId", FailedMetricId), Text("@WaitingBand", WaitingBand, 7), Flag("@IncludeFailureColumns", true));
            var choices = await ReadAsync("StaffWorkbench");
            Standards = choices[2];
            Metrics = choices[4];
            Rows = result[0];
            RulingsThisWeek = result[1][0].Id("rulings_this_week");
        });
    }
}
