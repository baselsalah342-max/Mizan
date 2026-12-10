using Mizan.Demo;
using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Analyst;

public class ActivitiesModel : PageModel
{
    [BindProperty(SupportsGet = true)] public string? Company { get; set; }
    [BindProperty(SupportsGet = true)] public string? Classification { get; set; }
    [BindProperty(SupportsGet = true)] public string? Standard { get; set; } = ActivitiesFixtures.Standard;
    [BindProperty(SupportsGet = true)] public bool ShowAdd { get; set; }
    [BindProperty] public ActivityInput? Input { get; set; }
    public IReadOnlyList<CompanyActivity> Rows { get; private set; } = [];
    public string? Feedback { get; private set; }

    public void OnGet()
    {
        Input = new();
        LoadRows();
    }

    public void OnPost()
    {
        ShowAdd = true;
        Input ??= new();
        LoadRows();
        if (!ActivitiesFixtures.Companies.Any(company => company.Ticker == Input.Company))
            ModelState.AddModelError("Input.Company", "Select a listed company.");
        if (!ActivitiesFixtures.Classifications.Contains(Input.Classification ?? ""))
            ModelState.AddModelError("Input.Classification", "Select Permitted, Doubtful or Prohibited.");
        if (string.IsNullOrWhiteSpace(Input.Description))
            ModelState.AddModelError("Input.Description", "Enter an activity description.");
        if (Input.ValidFrom is { } date && (date.Year < 2000 || date > DateOnly.FromDateTime(DateTime.UtcNow)))
            ModelState.AddModelError("Input.ValidFrom", "Use a date from 1 Jan 2000 through today.");
        if (!ModelState.IsValid) return;
        Feedback = $"Simulation only: {Input.Description!.Trim()} for {ActivitiesFixtures.CompanyName(Input.Company!)} would be classified as {Input.Classification} with a {Input.Share:0.##}% revenue share. No activity or classification version was saved.";
    }

    private void LoadRows()
    {
        if (!string.IsNullOrEmpty(Company) && !ActivitiesFixtures.Companies.Any(company => company.Ticker == Company))
            ModelState.AddModelError(nameof(Company), "Select a listed company or All companies.");
        if (!string.IsNullOrEmpty(Classification) && !ActivitiesFixtures.Classifications.Contains(Classification))
            ModelState.AddModelError(nameof(Classification), "Select a listed classification or Any.");
        if (Standard != ActivitiesFixtures.Standard)
            ModelState.AddModelError(nameof(Standard), "Only AAOIFI v2024 is available in this preview.");
        var validFilters = new[] { nameof(Company), nameof(Classification), nameof(Standard) }
            .All(key => !ModelState.TryGetValue(key, out var entry) || entry.Errors.Count == 0);
        Rows = validFilters ? ActivitiesFixtures.Rows.Where(row =>
            (string.IsNullOrEmpty(Company) || row.Ticker == Company) &&
            (string.IsNullOrEmpty(Classification) || row.Classification == Classification)).ToArray() : [];
    }

    public class ActivityInput
    {
        [Required] public string? Company { get; set; }
        [Required, StringLength(180)] public string? Description { get; set; }
        [Required, Range(typeof(decimal), "0", "100", ErrorMessage = "Revenue share must be between 0 and 100%.")]
        public decimal? Share { get; set; }
        [Required] public string? Classification { get; set; }
        [Required, DataType(DataType.Date)] public DateOnly? ValidFrom { get; set; }
    }
}
