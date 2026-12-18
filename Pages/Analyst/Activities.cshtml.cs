using System.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Analyst;

public class ActivitiesModel(StaffStore store, ILogger<ActivitiesModel> logger) : StaffPageModel(store, logger)
{
    public static IReadOnlyList<string> Classifications { get; } = ["Permitted", "Doubtful", "Prohibited"];
    [BindProperty(SupportsGet = true)] public int? CompanyId { get; set; }
    [BindProperty(SupportsGet = true)] public int? StandardId { get; set; }
    [BindProperty] public DateTime? ValidFrom { get; set; }
    [BindProperty] public int? ExpectedVersion { get; set; }
    [BindProperty] public List<ActivityInput> Rows { get; set; } = [];
    public IReadOnlyList<StaffRow> Companies { get; private set; } = [];
    public IReadOnlyList<StaffRow> Standards { get; private set; } = [];
    public IReadOnlyList<StaffRow> History { get; private set; } = [];
    public bool CanEdit => CompanyId is > 0 && Standards.Any(row => row.Id("standard_id") == StandardId && row.Flag("active"));

    public Task<IActionResult> OnGetAsync() => LoadAsync(async () =>
    {
        await RefreshAsync();
        if (!CanEdit) return;

        ValidFrom = DateTime.UtcNow.Date;
        ExpectedVersion = History.Count == 0 ? 0 : History[0].Id("version_no");
        Rows = History.Where(row => row.Id("version_no") == ExpectedVersion)
            .Select(row => new ActivityInput
            {
                Name = row.Text("activity"), Description = row.Text("description"),
                Share = row.Number("revenue_share"), Classification = row.Text("classification")
            }).ToList();
        if (Rows.Count == 0) Rows.Add(new());
    });

    public async Task<IActionResult> OnPostAsync()
    {
        var entries = Rows.Where(row => !string.IsNullOrWhiteSpace(row.Name)
            || !string.IsNullOrWhiteSpace(row.Description) || row.Share.HasValue).ToArray();
        if (CompanyId is not > 0 || StandardId is not > 0 || !ValidFrom.HasValue || ExpectedVersion is not >= 0)
            ModelState.AddModelError("", "Choose a company, active standard and effective date.");
        if (entries.Length is 0 or > 100 || entries.Any(row =>
            string.IsNullOrWhiteSpace(row.Name) || row.Name.Length > 150 ||
            string.IsNullOrWhiteSpace(row.Description) || row.Description.Length > 1000 ||
            row.Share is not (>= 0 and <= 100) || decimal.Round(row.Share.Value, 4) != row.Share ||
            !Classifications.Contains(row.Classification ?? "")) || entries.Sum(row => row.Share) != 100)
            ModelState.AddModelError("", "Enter complete activity rows with valid classifications and shares totaling exactly 100%.");

        using var table = new DataTable();
        table.Columns.Add("Name", typeof(string));
        table.Columns.Add("Description", typeof(string));
        table.Columns.Add("RevenueShare", typeof(decimal));
        table.Columns.Add("Classification", typeof(string));
        if (ModelState.IsValid)
            foreach (var row in entries) table.Rows.Add(row.Name!.Trim(), row.Description!.Trim(), row.Share!.Value, row.Classification);

        return await SaveAsync("ScholarSaveActivitySnapshot", RefreshAsync, () =>
        {
            Feedback = "Company activity snapshot saved.";
            return RedirectToPage(new { companyId = CompanyId, standardId = StandardId });
        }, Id("@CompanyId", CompanyId), Id("@StandardId", StandardId), Date("@ValidFrom", ValidFrom),
            new SqlParameter("@Rows", SqlDbType.Structured) { TypeName = "dbo.ActivitySnapshotInput", Value = table },
            Id("@ExpectedVersion", ExpectedVersion));
    }

    private async Task RefreshAsync()
    {
        var choices = await ReadAsync("StaffWorkbench");
        Companies = choices[0];
        Standards = choices[2];
        if (CompanyId.HasValue || StandardId.HasValue)
            History = (await ReadAsync("StaffActivities", Id("@CompanyId", CompanyId), Id("@StandardId", StandardId)))[0];
    }

    public class ActivityInput
    {
        public string? Name { get; set; }
        public string? Description { get; set; }
        public decimal? Share { get; set; }
        public string? Classification { get; set; }
    }
}
