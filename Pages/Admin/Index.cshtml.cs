using Microsoft.AspNetCore.Mvc;
using Mizan.Data;

namespace Mizan.Pages.Admin;

public class IndexModel(StaffStore store, ILogger<IndexModel> logger) : StaffPageModel(store, logger)
{
    public StaffRow? Totals { get; private set; }
    public IReadOnlyList<StaffRow> Stocks { get; private set; } = [];
    public IReadOnlyList<StaffRow> Activity { get; private set; } = [];

    public Task<IActionResult> OnGetAsync() => LoadAsync(RefreshAsync);
    public async Task<IActionResult> OnGetReportAsync()
    {
        var result = await LoadAsync(RefreshAsync);
        if (Totals is not { } totals) return result;
        var lines = new List<string>
        {
            "Measure,Current count",
            $"Registered users,{totals.Id("users")}",
            $"Suspended users,{totals.Id("suspended")}",
            $"Active companies,{totals.Id("companies")}",
            $"Listed stocks,{totals.Id("listings")}",
            $"Missing or older quotes,{totals.Id("stale_quotes")}",
            "",
            "Listing status,Count"
        };
        lines.AddRange(Stocks.Select(row => $"{row.Text("current_status")},{row.Id("listings")}"));
        lines.AddRange(["", "Month (UTC),Screening status,Count"]);
        lines.AddRange(Activity.Select(row => $"{row.Date("month"):yyyy-MM},{row.Text("status")},{row.Id("results")}"));
        Response.Headers.CacheControl = "no-store";
        return File(System.Text.Encoding.UTF8.GetBytes(string.Join("\r\n", lines)), "text/csv; charset=utf-8", "mizan-admin-report.csv");
    }

    private async Task RefreshAsync()
    {
        var data = await ReadAsync("AdminAnalytics");
        Totals = data[0][0];
        Stocks = data[1];
        Activity = data[2];
    }
}
