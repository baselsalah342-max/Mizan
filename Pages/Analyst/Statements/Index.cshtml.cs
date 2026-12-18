using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Analyst.Statements;

public class IndexModel(StaffStore store, ILogger<IndexModel> logger) : StaffPageModel(store, logger)
{
    [BindProperty(SupportsGet = true)] public int? CompanyId { get; set; }
    public IReadOnlyList<StaffRow> Companies { get; private set; } = [];
    public IReadOnlyList<StaffRow> Statements { get; private set; } = [];
    public IReadOnlyList<StaffRow> Figures { get; private set; } = [];
    public StaffRow? Selected { get; private set; }

    public async Task<IActionResult> OnGetAsync(int? statementId)
    {
        var action = await LoadAsync(async () =>
        {
            Companies = (await ReadAsync("StaffWorkbench"))[0];
            Statements = (await ReadAsync("StaffStatements", Id("@CompanyId", CompanyId)))[0];
            if (statementId.HasValue)
            {
                var result = await ReadAsync("StaffStatements", Id("@CompanyId", CompanyId), Id("@StatementId", statementId));
                Selected = result[0].SingleOrDefault();
                Figures = result[1];
            }
        });
        return statementId.HasValue && Selected is null && !Unavailable && action is PageResult ? NotFound() : action;
    }
}
