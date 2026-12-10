using Mizan.Demo;

namespace Mizan.Pages.Analyst.Statements;

public record FinancialFigures(decimal Debt, decimal Deposits, decimal Revenue, decimal NonCompliantIncome, decimal Assets, decimal LiquidAssets);
public record DemoStatement(string Id, string Ticker, DateOnly PeriodEnd, int Version, int? CorrectsVersion,
    string SubmittedBy, DateOnly Submitted, bool IsCurrent, FinancialFigures Figures)
{
    public string Company => SampleData.Stocks.First(stock => stock.Ticker == Ticker).Company;
    public string Label => $"{Company} · {PeriodEnd:d MMM yyyy} · Version {Version}";
    public string State => IsCurrent ? "Current" : "Archived";
}

public static class StatementFixtures
{
    // Immutable fictional statements; their identifiers are checked again on every request.
    public static IReadOnlyList<DemoStatement> Rows { get; } = Array.AsReadOnly(new DemoStatement[]
    {
        new("ndfd-2025-v2", "NDFD", new(2025, 12, 31), 2, 1, "Omar Farouk", new(2026, 3, 14), true,
            new(180000000m, 90000000m, 1980000000m, 41580000m, 3240000000m, 1328400000m)),
        new("ndfd-2025-v1", "NDFD", new(2025, 12, 31), 1, null, "Omar Farouk", new(2026, 3, 2), false,
            new(180000000m, 90000000m, 1900000000m, 39900000m, 3240000000m, 1328400000m)),
        new("clog-2025-v1", "CLOG", new(2025, 12, 31), 1, null, "Dina Samir", new(2026, 3, 20), true,
            new(412000000m, 96500000m, 1980000000m, 35640000m, 3240000000m, 2404000000m)),
        new("gzcm-2025-v1", "GZCM", new(2025, 12, 31), 1, null, "Dina Samir", new(2026, 3, 22), true,
            new(120000000m, 45000000m, 980000000m, 20580000m, 1540000000m, 631400000m)),
        new("lxtl-2025-v1", "LXTL", new(2025, 12, 31), 1, null, "Omar Farouk", new(2026, 3, 25), true,
            new(50000000m, 10000000m, 310000000m, 6510000m, 480000000m, 196800000m))
    });
    public static DemoStatement? Find(string? id) => Rows.FirstOrDefault(row => row.Id == id);
}
