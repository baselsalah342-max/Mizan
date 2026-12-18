using System.ComponentModel.DataAnnotations;
using System.Data;
using Microsoft.Data.SqlClient;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Data;
using static Mizan.Data.StaffStore;

namespace Mizan.Pages.Analyst.Statements;

public class AddModel(StaffStore store, ILogger<AddModel> logger) : StaffPageModel(store, logger)
{
    [BindProperty] public StatementInput Input { get; set; } = new();
    public IReadOnlyList<StaffRow> Companies { get; private set; } = [];

    public async Task<IActionResult> OnGetAsync(int? corrects, int? companyId)
    {
        Input.CompanyId = companyId;
        var action = await LoadAsync(async () =>
        {
            await LoadCompaniesAsync();
            if (!corrects.HasValue) return;

            var result = await ReadAsync("StaffStatements", Id("@StatementId", corrects));
            var statement = result[0].SingleOrDefault();
            if (statement is null || statement.Date("archived_at") is not null) return;
            var figures = result[1].ToDictionary(row => row.Text("name"), row => row.Number("measured_value"));
            Input = new()
            {
                CompanyId = statement.Id("company_id"), PeriodEnd = statement.Date("period_end"), CorrectedFrom = corrects,
                TotalAssets = figures.GetValueOrDefault("Total assets"), TotalDebt = figures.GetValueOrDefault("Total debt"),
                CashDeposits = figures.GetValueOrDefault("Cash and interest deposits"), LiquidAssets = figures.GetValueOrDefault("Liquid assets"),
                TotalRevenue = figures.GetValueOrDefault("Total revenue"), NonCompliantIncome = figures.GetValueOrDefault("Non-compliant income"),
                DebtRatio = figures.GetValueOrDefault("Debt ratio"), DepositRatio = figures.GetValueOrDefault("Deposit ratio"),
                IncomeRatio = figures.GetValueOrDefault("Income ratio"), LiquidityRatio = figures.GetValueOrDefault("Liquidity ratio")
            };
        });
        return corrects.HasValue && Input.CorrectedFrom is null && !Unavailable && action is PageResult ? NotFound() : action;
    }

    public Task<IActionResult> OnPostAsync()
    {
        var statementId = Output("@StatementId");
        var screenedCount = Output("@ScreenedCount");
        var skippedCount = Output("@SkippedCount");
        var note = new SqlParameter("@ScreeningNote", SqlDbType.NVarChar, 400) { Direction = ParameterDirection.Output };
        return SaveAsync("ScholarAddStatement", LoadCompaniesAsync, () =>
        {
            var screened = (int)screenedCount.Value;
            var skipped = (int)skippedCount.Value;
            Feedback = screened + skipped == 0
                ? "Financial statement saved. This company has no listings to screen."
                : $"Financial statement saved. Automatically screened {screened} of {screened + skipped} listings.";
            if (note.Value is string detail) Feedback += " " + detail;
            return RedirectToPage("Index", new { companyId = Input.CompanyId, statementId = (int)statementId.Value });
        }, Id("@CompanyId", Input.CompanyId), Date("@PeriodEnd", Input.PeriodEnd), Id("@CorrectedFrom", Input.CorrectedFrom),
            Number("@TotalAssets", Input.TotalAssets), Number("@TotalDebt", Input.TotalDebt), Number("@CashDeposits", Input.CashDeposits),
            Number("@LiquidAssets", Input.LiquidAssets), Number("@TotalRevenue", Input.TotalRevenue),
            Number("@NonCompliantIncome", Input.NonCompliantIncome), Number("@DebtRatio", Input.DebtRatio),
            Number("@DepositRatio", Input.DepositRatio), Number("@IncomeRatio", Input.IncomeRatio),
            Number("@LiquidityRatio", Input.LiquidityRatio), statementId, screenedCount, skippedCount, note);
    }

    private async Task LoadCompaniesAsync() => Companies = (await ReadAsync("StaffWorkbench"))[0];

    public class StatementInput
    {
        public int? CorrectedFrom { get; set; }
        [Required] public int? CompanyId { get; set; }
        [Required, DataType(DataType.Date)] public DateTime? PeriodEnd { get; set; }
        [Required, Range(typeof(decimal), "0", "999999999999999.9999")] public decimal? TotalAssets { get; set; }
        [Required, Range(typeof(decimal), "0", "999999999999999.9999")] public decimal? TotalDebt { get; set; }
        [Required, Range(typeof(decimal), "0", "999999999999999.9999")] public decimal? CashDeposits { get; set; }
        [Required, Range(typeof(decimal), "0", "999999999999999.9999")] public decimal? LiquidAssets { get; set; }
        [Required, Range(typeof(decimal), "0", "999999999999999.9999")] public decimal? TotalRevenue { get; set; }
        [Required, Range(typeof(decimal), "0", "999999999999999.9999")] public decimal? NonCompliantIncome { get; set; }
        [Range(0, 100)] public decimal? DebtRatio { get; set; }
        [Range(0, 100)] public decimal? DepositRatio { get; set; }
        [Range(0, 100)] public decimal? IncomeRatio { get; set; }
        [Range(0, 100)] public decimal? LiquidityRatio { get; set; }
    }
}
