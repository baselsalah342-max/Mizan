using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Analyst.Statements;

public class AddModel : PageModel
{
    [BindProperty] public StatementInput? Input { get; set; }
    public string? Feedback { get; private set; }
    public IEnumerable<DemoStatement> CorrectionChoices => StatementFixtures.Rows.Where(row => row.IsCurrent);

    public void OnGet(string? corrects)
    {
        Input = new();
        if (string.IsNullOrEmpty(corrects)) return;
        var statement = StatementFixtures.Find(corrects);
        if (statement is null || !statement.IsCurrent)
        {
            ModelState.AddModelError("Input.CorrectsId", "Only a listed current statement can be corrected.");
            return;
        }
        Input = new StatementInput
        {
            Company = statement.Ticker,
            PeriodEnd = statement.PeriodEnd,
            CorrectsId = statement.Id,
            Debt = statement.Figures.Debt,
            Deposits = statement.Figures.Deposits,
            Revenue = statement.Figures.Revenue,
            NonCompliantIncome = statement.Figures.NonCompliantIncome,
            Assets = statement.Figures.Assets,
            LiquidAssets = statement.Figures.LiquidAssets
        };
    }

    public void OnPost()
    {
        Input ??= new();
        if (!SampleData.Stocks.Any(stock => stock.Ticker == Input.Company))
            ModelState.AddModelError("Input.Company", "Select a listed company.");
        if (Input.PeriodEnd is { } date && (date.Year < 2000 || date > DateOnly.FromDateTime(DateTime.UtcNow)))
            ModelState.AddModelError("Input.PeriodEnd", "Use a period end from 1 Jan 2000 through today.");
        var correction = StatementFixtures.Find(Input.CorrectsId);
        if (!string.IsNullOrEmpty(Input.CorrectsId))
        {
            if (correction is null || !correction.IsCurrent || correction.Ticker != Input.Company || correction.PeriodEnd != Input.PeriodEnd)
                ModelState.AddModelError("Input.CorrectsId", "Choose a current version for the same company and period end.");
        }
        else if (StatementFixtures.Rows.Any(row => row.Ticker == Input.Company && row.PeriodEnd == Input.PeriodEnd))
            ModelState.AddModelError("Input.CorrectsId", "This company and period already have a statement. Select its current version to correct.");
        if (!ModelState.IsValid) return;
        var company = SampleData.Stocks.First(stock => stock.Ticker == Input.Company).Company;
        var version = correction is null ? 1 : correction.Version + 1;
        Feedback = $"Simulation only: {company} · {Input.PeriodEnd:d MMM yyyy} · Version {version} validated"
            + (correction is null ? "." : $", correcting Version {correction.Version}.")
            + " No statement was saved, no version was archived, and no screening was run.";
    }

    public class StatementInput : IValidatableObject
    {
        [Required] public string? Company { get; set; }
        [Required, DataType(DataType.Date)] public DateOnly? PeriodEnd { get; set; }
        public string? CorrectsId { get; set; }
        [Required, Range(typeof(decimal), "0", "1000000000000000", ErrorMessage = "Enter debt from 0 to 1,000,000,000,000,000 EGP.")]
        public decimal? Debt { get; set; }
        [Required, Range(typeof(decimal), "0", "1000000000000000", ErrorMessage = "Enter deposits from 0 to 1,000,000,000,000,000 EGP.")]
        public decimal? Deposits { get; set; }
        [Required, Range(typeof(decimal), "0", "1000000000000000", ErrorMessage = "Enter revenue from 0 to 1,000,000,000,000,000 EGP.")]
        public decimal? Revenue { get; set; }
        [Required, Range(typeof(decimal), "0", "1000000000000000", ErrorMessage = "Enter income from 0 to 1,000,000,000,000,000 EGP.")]
        public decimal? NonCompliantIncome { get; set; }
        [Required, Range(typeof(decimal), "0", "1000000000000000", ErrorMessage = "Enter assets from 0 to 1,000,000,000,000,000 EGP.")]
        public decimal? Assets { get; set; }
        [Required, Range(typeof(decimal), "0", "1000000000000000", ErrorMessage = "Enter liquid assets from 0 to 1,000,000,000,000,000 EGP.")]
        public decimal? LiquidAssets { get; set; }

        public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
        {
            if (NonCompliantIncome > Revenue)
                yield return new("Non-compliant income cannot exceed total revenue.", [nameof(NonCompliantIncome)]);
            if (LiquidAssets > Assets)
                yield return new("Liquid assets cannot exceed total assets.", [nameof(LiquidAssets)]);
            if (Deposits > Assets)
                yield return new("Interest-bearing deposits cannot exceed total assets.", [nameof(Deposits)]);
        }
    }
}
