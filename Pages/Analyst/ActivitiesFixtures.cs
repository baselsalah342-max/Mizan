using Mizan.Demo;

namespace Mizan.Pages.Analyst;

public record CompanyActivity(string Ticker, string Description, decimal Share, string Classification, int Version, DateOnly ValidFrom);

// Fictional, immutable rows for the company activity preview only.
public static class ActivitiesFixtures
{
    public const string Standard = "AAOIFI v2024";
    public static IReadOnlyList<string> Classifications { get; } = Array.AsReadOnly(new[] { "Permitted", "Doubtful", "Prohibited" });
    public static IReadOnlyList<(string Ticker, string Name)> Companies { get; } = Array.AsReadOnly(
        SampleData.Stocks.Select(stock => (stock.Ticker, stock.Company)).Append(("MBRW", "Memphis Brewing")).ToArray());
    public static string CompanyName(string ticker) => Companies.First(company => company.Ticker == ticker).Name;
    public static IReadOnlyList<CompanyActivity> Rows { get; } = Array.AsReadOnly(new CompanyActivity[]
    {
        new("NDFD", "Packaged foods", 71m, "Permitted", 3, new(2026, 1, 1)),
        new("NDFD", "Interest income", 3m, "Doubtful", 3, new(2026, 1, 1)),
        new("CLOG", "Freight forwarding", 82m, "Permitted", 2, new(2026, 7, 1)),
        new("MBRW", "Alcoholic beverages", 100m, "Prohibited", 1, new(2025, 1, 1)),
        new("AMBK", "Interest-based lending", 81m, "Prohibited", 4, new(2026, 1, 1)),
        new("GZCM", "Cement manufacturing", 97m, "Permitted", 2, new(2026, 1, 1))
    });
}
