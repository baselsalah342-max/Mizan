using Mizan.Demo;

namespace Mizan.Pages.Stocks;

public record BusinessActivity(string Name, decimal Share, string Classification);

// Fictional activity breakdowns and daily movements supplement the shared stock fixtures.
public static class StockPreviewData
{
    public static bool Passes(ScreeningRule rule) => rule.Measured <= rule.Limit;

    public static decimal DailyChange(string ticker) => ticker switch
    {
        "NDFD" => 1.2m, "CLOG" => -0.6m, "SPHM" => 0.4m,
        "AMBK" => -1.9m, "GZCM" => 2.3m, "DNRG" => 0.9m, _ => 0m
    };

    public static IReadOnlyList<BusinessActivity> Activities(string ticker) => ticker switch
    {
        "NDFD" => [new("Packaged foods", 71m, "Permitted"), new("Dairy", 26m, "Permitted"), new("Interest income", 3m, "Doubtful")],
        "CLOG" => [new("Freight transport", 97m, "Permitted"), new("Interest income", 3m, "Doubtful")],
        "LXTL" => [new("Textile production", 90m, "Permitted"), new("Unclassified services", 10m, "Under review")],
        "GZCM" => [new("Cement production", 100m, "Permitted")],
        "SPHM" => [new("Pharmaceutical production", 100m, "Permitted")],
        "DNRG" => [new("Energy services", 100m, "Permitted")],
        "AMBK" => [new("Conventional interest-based banking", 100m, "Prohibited")],
        _ => []
    };
}
