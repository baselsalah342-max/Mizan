using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Analyst;

public class ResultModel(StaffStore store, ILogger<ResultModel> logger) : StaffPageModel(store, logger)
{
    public StaffRow? Result { get; private set; }
    public IReadOnlyList<StaffRow> Rules { get; private set; } = [];
    public IReadOnlyList<StaffRow> Activities { get; private set; } = [];
    public IReadOnlyList<StaffRow> Rulings { get; private set; } = [];
    [BindProperty] public int? ExpectedRulingId { get; set; }
    [BindProperty, Required] public string? Decision { get; set; } = "review";
    [BindProperty, Required, StringLength(2000, MinimumLength = 20)] public string? Justification { get; set; }

    public Task<IActionResult> OnGetAsync(int id) => id <= 0
        ? Task.FromResult<IActionResult>(NotFound()) : LoadAsync(() => RefreshAsync(id));

    public Task<IActionResult> OnPostAsync(int id)
    {
        if (id <= 0) return Task.FromResult<IActionResult>(NotFound());
        if (ExpectedRulingId is not >= 0) return Task.FromResult<IActionResult>(BadRequest());
        if (Justification?.Trim().Length < 20)
            ModelState.AddModelError(nameof(Justification), "Enter at least 20 characters of justification.");
        return SaveAsync("ScholarRuling", () => RefreshAsync(id), () =>
        {
            Feedback = "Ruling saved.";
            return RedirectToPage(new { id });
        }, Id("@ResultId", id), Text("@Action", Decision, 10), Text("@Justification", Justification, 2000), Id("@ExpectedRulingId", ExpectedRulingId));
    }

    private async Task RefreshAsync(int id)
    {
        var result = await ReadAsync("StaffResult", Id("@ResultId", id));
        Result = result[0].Single();
        Rules = result[1];
        Activities = result[2];
        Rulings = result[3];
        ExpectedRulingId ??= Rulings.FirstOrDefault()?.Id("ruling_id") ?? 0;
    }
}
