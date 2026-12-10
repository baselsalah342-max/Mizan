using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Admin;

public class CompaniesModel : PageModel
{
    public IReadOnlyList<PreviewCompany> Companies { get; private set; } = CompaniesFixtures.Companies;
    public IReadOnlyList<PreviewSector> Sectors { get; private set; } = CompaniesFixtures.Sectors;
    public CompanyInput Company { get; set; } = new();
    public MergeInput Merge { get; set; } = new();
    public string? Form { get; private set; }
    public string? Feedback { get; private set; }

    public void OnGet(string? form)
    {
        if (form is not null && form is not ("add" or "merge")) ModelState.AddModelError("", "Select Add company or Merge sectors.");
        else Form = form;
    }

    public void OnPostAdd([Bind(Prefix = "Company")] CompanyInput company)
    {
        Company = company;
        Form = "add";
        if (!IsActiveSector(company.Sector)) ModelState.AddModelError("Company.Sector", "Select a known active sector.");
        if (Companies.Any(x => string.Equals(x.Name, company.Name?.Trim(), StringComparison.OrdinalIgnoreCase)))
            ModelState.AddModelError("Company.Name", "This sample company already exists.");
        if (!ModelState.IsValid) return;
        Companies = Companies.Append(new(company.Name.Trim(), company.Sector, 0, "Active")).ToArray();
        Sectors = Sectors.Select(x => x.Name == company.Sector ? x with { Companies = x.Companies + 1 } : x).ToArray();
        Feedback = "Simulated company shown below. No reference data was saved; reload resets the preview.";
        Form = null;
    }

    public void OnPostMerge([Bind(Prefix = "Merge")] MergeInput merge)
    {
        Merge = merge;
        Form = "merge";
        if (!IsActiveSector(merge.Source)) ModelState.AddModelError("Merge.Source", "Select a known active source sector.");
        if (!IsActiveSector(merge.Target)) ModelState.AddModelError("Merge.Target", "Select a known active destination sector.");
        if (merge.Source == merge.Target) ModelState.AddModelError("Merge.Target", "Choose two different sectors.");
        if (!ModelState.IsValid) return;
        var count = Sectors.Single(x => x.Name == merge.Source).Companies;
        Companies = Companies.Select(x => x.Sector == merge.Source ? x with { Sector = merge.Target } : x).ToArray();
        Sectors = Sectors.Select(x => x.Name == merge.Source ? x with { Companies = 0, State = $"Merged into {merge.Target}" }
            : x.Name == merge.Target ? x with { Companies = x.Companies + count } : x).ToArray();
        Feedback = $"Simulated merge of {merge.Source} into {merge.Target}. The source remains visible as merged; no history or reference data changed. Reload resets the preview.";
        Form = null;
    }

    private static bool IsActiveSector(string? name) => CompaniesFixtures.Sectors.Any(x => x.Name == name && x.State == "Active");

    public class CompanyInput
    {
        [Required, StringLength(100)] public string Name { get; set; } = "";
        [Required] public string Sector { get; set; } = "";
    }
    public class MergeInput
    {
        [Required] public string Source { get; set; } = "";
        [Required] public string Target { get; set; } = "";
    }
}
