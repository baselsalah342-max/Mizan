
namespace Mizan.Demo;

public record CompanyActivity(string Ticker, string Description, decimal Share, string Classification, int Version, DateOnly ValidFrom)
{
    public string Name => Description;
}

// One fictional activity breakdown is shared by investor details and scholar review pages.
public static class ActivitiesFixtures
{
    public const string Standard = "AAOIFI v2024";
    public static IReadOnlyList<string> Classifications { get; } = Array.AsReadOnly(new[] { "Permitted", "Doubtful", "Prohibited" });
    public static IReadOnlyList<(string Ticker, string Name)> Companies { get; } = Array.AsReadOnly(
        SampleData.Stocks.Select(stock => (stock.Ticker, stock.Company)).ToArray());
    public static string CompanyName(string ticker) => Companies.First(company => company.Ticker == ticker).Name;
    public static IReadOnlyList<CompanyActivity> Rows { get; } = Array.AsReadOnly(new CompanyActivity[]
    {
        new("NDFD", "Packaged foods", 71m, "Permitted", 3, new(2026, 1, 1)),
        new("NDFD", "Dairy", 26m, "Permitted", 3, new(2026, 1, 1)),
        new("NDFD", "Interest income", 3m, "Doubtful", 3, new(2026, 1, 1)),
        new("CLOG", "Freight forwarding", 82m, "Permitted", 2, new(2026, 7, 1)),
        new("CLOG", "Warehouse leasing", 14m, "Permitted", 2, new(2026, 7, 1)),
        new("CLOG", "Interest income", 4m, "Doubtful", 2, new(2026, 7, 1)),
        new("LXTL", "Textile manufacturing", 98m, "Permitted", 1, new(2026, 1, 1)),
        new("LXTL", "Other income awaiting classification", 2m, "Doubtful", 1, new(2026, 1, 1)),
        new("SPHM", "Pharmaceutical production", 100m, "Permitted", 1, new(2026, 1, 1)),
        new("DNRG", "Energy services", 100m, "Permitted", 1, new(2026, 1, 1)),
        new("MBRW", "Alcoholic beverages", 100m, "Prohibited", 1, new(2025, 1, 1)),
        new("AMBK", "Interest-based lending", 81m, "Prohibited", 4, new(2026, 1, 1)),
        new("AMBK", "Fee-based banking services", 19m, "Permitted", 4, new(2026, 1, 1)),
        new("GZCM", "Interest income", 3m, "Doubtful", 2, new(2026, 1, 1)),
        new("GZCM", "Cement manufacturing", 97m, "Permitted", 2, new(2026, 1, 1))
    });
}
