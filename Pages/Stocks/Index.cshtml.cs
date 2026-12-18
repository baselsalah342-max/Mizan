using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.Data.SqlClient;
using Mizan.Data;
using Mizan.Demo;

namespace Mizan.Pages.Stocks;

public class IndexModel(StockCatalog catalog, ILogger<IndexModel> logger) : PageModel
{
    [BindProperty(SupportsGet = true), StringLength(100, ErrorMessage = "Search must be 100 characters or fewer.")]
    public string? Search { get; set; }
    [BindProperty(SupportsGet = true)] public string? Sector { get; set; }
    [BindProperty(SupportsGet = true)] public string? Status { get; set; }
    [BindProperty(SupportsGet = true)] public string? Standard { get; set; }
    [BindProperty(SupportsGet = true), Range(1, StockCatalog.MaxPage)] public int PageNumber { get; set; } = 1;

    public bool UsesDatabase => catalog.Enabled;
    public bool DatabaseUnavailable { get; private set; }
    public IReadOnlyList<StockFilter> DatabaseSectors { get; private set; } = [];
    public IReadOnlyList<StockFilter> DatabaseStandards { get; private set; } = [];
    public IReadOnlyList<string> Sectors { get; } = SampleData.Stocks.Select(stock => stock.Sector).Distinct().Order().ToArray();
    public IReadOnlyList<string> Statuses { get; } = ["Compliant", "Under review", "Non-compliant"];
    public IReadOnlyList<StockListRow> Results { get; private set; } = [];
    public int Total { get; private set; }
    public bool HasNextPage => UsesDatabase && PageNumber < StockCatalog.MaxPage && PageNumber * StockCatalog.PageSize < Total;
    public bool HasPreviousPage => UsesDatabase && PageNumber > 1;

    public async Task<IActionResult> OnGetAsync(CancellationToken cancellationToken)
    {
        if (Status is not null && !Statuses.Contains(Status))
            ModelState.AddModelError(nameof(Status), "Choose a status from the list.");

        if (!UsesDatabase)
        {
            LoadPreview();
            return Page();
        }

        var sectorId = ReadFilterId(Sector, nameof(Sector));
        var standardId = ReadFilterId(Standard, nameof(Standard));
        if (!ModelState.IsValid) return Page();

        try
        {
            var results = await catalog.SearchAsync(Search?.Trim(), sectorId, Status, standardId, PageNumber, cancellationToken);
            DatabaseSectors = results.Sectors;
            DatabaseStandards = results.Standards;
            if (sectorId is not null && !DatabaseSectors.Any(item => item.Id == sectorId))
                ModelState.AddModelError(nameof(Sector), "Choose a listed sector.");
            Results = results.Rows;
            Total = results.Total;
        }
        catch (SqlException exception) when (exception.Number == 51003)
        {
            ModelState.AddModelError(nameof(Standard), "Choose a listed standard.");
        }
        catch (SqlException exception)
        {
            logger.LogWarning("SQL stock screener unavailable (SQL error {ErrorNumber}).", exception.Number);
            DatabaseUnavailable = true;
            Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
        }
        return Page();
    }

    private void LoadPreview()
    {
        Standard ??= "AAOIFI v2024";
        if (Sector is not null && !Sectors.Contains(Sector))
            ModelState.AddModelError(nameof(Sector), "Choose a sector from the list.");
        if (Standard != "AAOIFI v2024")
            ModelState.AddModelError(nameof(Standard), "Only the sample AAOIFI v2024 standard is available.");
        if (!ModelState.IsValid) return;

        var search = Search?.Trim();
        Results = SampleData.Stocks.Where(stock =>
                (string.IsNullOrEmpty(search) || stock.Ticker.Contains(search, StringComparison.OrdinalIgnoreCase)
                    || stock.Company.Contains(search, StringComparison.OrdinalIgnoreCase))
                && (Sector is null || stock.Sector == Sector)
                && (Status is null || stock.Status == Status))
            .Select(stock =>
            {
                var rules = SampleData.Rules(stock.Ticker);
                return new StockListRow(stock.Ticker, stock.Company, stock.Sector, stock.Status, stock.Price,
                    StockPreviewData.DailyChange(stock.Ticker), rules.Count(rule => rule.Passes), rules.Length);
            }).ToArray();
        Total = SampleData.Stocks.Length;
    }

    private int? ReadFilterId(string? value, string field)
    {
        if (string.IsNullOrEmpty(value)) return null;
        if (int.TryParse(value, out var id) && id > 0) return id;
        ModelState.AddModelError(field, "Choose an option from the list.");
        return null;
    }
}
