using Microsoft.AspNetCore.Mvc;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Analyst;

public class ManualModel(StaffStore store, ILogger<ManualModel> logger) : StaffPageModel(store, logger)
{
    [BindProperty(SupportsGet = true)] public int? StockId { get; set; }
    [BindProperty] public int? StatementId { get; set; }
    [BindProperty] public int? StandardId { get; set; }
    public IReadOnlyList<StaffRow> Stocks { get; private set; } = [];
    public IReadOnlyList<StaffRow> Statements { get; private set; } = [];
    public IReadOnlyList<StaffRow> Runs { get; private set; } = [];
    public IReadOnlyList<StaffRow> Standards { get; private set; } = [];

    public Task<IActionResult> OnGetAsync() => LoadAsync(RefreshAsync);

    public Task<IActionResult> OnPostAsync()
    {
        if (StockId is not > 0 || StatementId is not > 0 || StandardId is not > 0)
            ModelState.AddModelError("", "Choose a listed stock, a current statement and an active standard.");
        var resultId = Output("@ResultId");
        return SaveAsync("ScholarManualScreen", RefreshAsync, () =>
        {
            Feedback = "Screening recorded.";
            return RedirectToPage("Result", new { id = (int)resultId.Value });
        }, Id("@StockId", StockId), Id("@StatementId", StatementId), Id("@StandardId", StandardId), resultId);
    }

    private async Task RefreshAsync()
    {
        var result = await ReadAsync("StaffWorkbench", Id("@StockId", StockId));
        Stocks = result[1];
        Standards = result[2];
        Statements = result[3];
        Runs = result[5];
    }
}
