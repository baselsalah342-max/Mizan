using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Accounts;
using Mizan.Data;

namespace Mizan.Pages;

public abstract class StaffPageModel(StaffStore store, ILogger logger) : PageModel
{
    protected int ActorId => AccountAccess.UserId(User);

    [TempData] public string? Feedback { get; set; }
    public bool Unavailable { get; private set; }

    protected Task<IReadOnlyList<StaffRow>[]> ReadAsync(string procedure, params SqlParameter[] parameters) =>
        store.ReadAsync(ActorId, procedure, HttpContext.RequestAborted, parameters);

    protected async Task<IActionResult> LoadAsync(Func<Task> load)
    {
        try
        {
            await load();
            return Page();
        }
        catch (SqlException exception) when (exception.Number == 51000) { return Forbid(); }
        catch (SqlException exception) when (exception.Number == 51001) { return NotFound(); }
        catch (SqlException exception) { return UnavailablePage(exception); }
    }

    protected async Task<IActionResult> SaveAsync(string procedure, Func<Task> reload, Func<IActionResult> success,
        params SqlParameter[] parameters)
    {
        if (!ModelState.IsValid) return await LoadAsync(reload);
        try
        {
            await store.WriteAsync(ActorId, procedure, HttpContext.RequestAborted, parameters);
            return success();
        }
        catch (SqlException exception) when (exception.Number == 51000) { return Forbid(); }
        catch (SqlException exception) when (exception.Number == 51001) { return NotFound(); }
        catch (SqlException exception) when (exception.Number is 2601 or 2627)
        {
            ModelState.AddModelError("", "That record already exists.");
            return await LoadAsync(reload);
        }
        catch (SqlException exception) when (exception.Number is >= 51002 and <= 51069)
        {
            ModelState.AddModelError("", exception.Message);
            return await LoadAsync(reload);
        }
        catch (SqlException exception) { return UnavailablePage(exception); }
    }

    private IActionResult UnavailablePage(SqlException exception)
    {
        logger.LogWarning("Staff operation failed (SQL error {Number}).", exception.Number);
        Unavailable = true;
        Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        ModelState.AddModelError("", "This workspace is temporarily unavailable.");
        return Page();
    }
}
