using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Admin;

public class CompaniesModel(StaffStore store, ILogger<CompaniesModel> logger) : StaffPageModel(store, logger)
{
    public IReadOnlyList<StaffRow> Companies { get; private set; } = [];
    public IReadOnlyList<StaffRow> Sectors { get; private set; } = [];
    public string? Form { get; private set; }
    public CompanyInput Company { get; private set; } = new();
    public MergeInput Merge { get; private set; } = new();

    public Task<IActionResult> OnGetAsync(string? form)
    {
        Form = form;
        return LoadAsync(RefreshAsync);
    }

    public Task<IActionResult> OnPostAddAsync([Bind(Prefix = "Company")] CompanyInput company)
    {
        Company = company;
        Form = "add";
        return SaveAsync("AdminAddCompany", RefreshAsync, () => Saved("Company added."),
            Id("@SectorId", company.Sector), Text("@Name", company.Name, 150));
    }

    public Task<IActionResult> OnPostSectorAsync([Required, StringLength(100)] string? name)
    {
        Form = "sector";
        return SaveAsync("AdminAddSector", RefreshAsync, () => Saved("Sector added."), Text("@Name", name, 100));
    }

    public Task<IActionResult> OnPostMergeAsync([Bind(Prefix = "Merge")] MergeInput merge)
    {
        Merge = merge;
        Form = "merge";
        return SaveAsync("AdminMergeSectors", RefreshAsync, () => Saved("Sectors merged."),
            Id("@SourceSectorId", merge.Source), Id("@TargetSectorId", merge.Target));
    }

    private async Task RefreshAsync()
    {
        var result = await ReadAsync("AdminCompanies");
        Companies = result[0];
        Sectors = result[1];
    }

    private IActionResult Saved(string message)
    {
        Feedback = message;
        return RedirectToPage();
    }

    public class CompanyInput
    {
        [Required, StringLength(150)] public string? Name { get; set; }
        [Required] public int? Sector { get; set; }
    }

    public class MergeInput
    {
        [Required] public int? Source { get; set; }
        [Required] public int? Target { get; set; }
    }
}
