using Microsoft.AspNetCore.Mvc;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Admin;

public class StandardsModel(StaffStore store, ILogger<StandardsModel> logger) : StaffPageModel(store, logger)
{
    public StandardsView? Standards { get; private set; }

    public Task<IActionResult> OnGetAsync(int? standardId) => LoadAsync(async () =>
    {
        var result = await ReadAsync("StaffStandards", Id("@StandardId", standardId));
        Standards = new(result[0], result[1], result[2]);
    });
}
