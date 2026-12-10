using System.Collections.Immutable;
using Mizan.Demo;

namespace Mizan.Pages.Analyst;

public sealed record ReviewActivity(string Name, decimal Share, string Classification);
public sealed record EarlierRuling(string Analyst, string Decision, DateOnly Date);
public sealed record ManualStatement(string Id, string Ticker, string Label, DateOnly Submitted, string By);
public sealed record ManualRun(string Ticker, string By, DateOnly Date);

// Fictional feature fixtures. Shared rule measurements take precedence over PDF examples;
// consequently only CLOG has a failed financial rule in this preview queue.
public static class ResultFixtures
{
    public const int WaitingDays = 6;
    public const int RuledThisWeek = 0;
    public static DateTime QuoteDate { get; } = new(2026, 12, 8, 15, 30, 0);
    public static DateOnly ScreenedDate(string ticker) => RecentRuns.Single(run => run.Ticker == ticker).Date;
    public const string Standard = "AAOIFI v2024";
    public const string StandardId = "aaoifi-2024";
    public static ImmutableArray<string> ReviewTickers { get; } = ["CLOG", "LXTL", "GZCM"];
    public static ImmutableArray<ManualStatement> Statements { get; } = [
        new("clog-2025-v1", "CLOG", "FY2025, version 1", new(2026, 3, 14), "Omar Farouk"),
        new("lxtl-2025-v1", "LXTL", "FY2025, version 1", new(2026, 3, 15), "Omar Farouk"),
        new("gzcm-2025-v1", "GZCM", "FY2025, version 1", new(2026, 3, 16), "Dina Samir")];
    public static ImmutableArray<ManualRun> RecentRuns { get; } = [
        new("CLOG", "Omar Farouk", new(2026, 12, 6)),
        new("LXTL", "Omar Farouk", new(2026, 12, 5)),
        new("GZCM", "Dina Samir", new(2026, 11, 30))];
    public static ImmutableArray<EarlierRuling> EarlierRulings(string ticker) => ticker == "CLOG"
        ? [new("Omar Farouk", "Kept under review: awaiting FY2026 Q3 figures", new(2026, 9, 14))]
        : [];
    public static ImmutableArray<ReviewActivity> Activities(string ticker) => ticker switch
    {
        "CLOG" => [new("Freight forwarding", 82m, "Permitted"), new("Warehouse leasing", 14m, "Permitted"), new("Interest income", 4m, "Doubtful")],
        "LXTL" => [new("Textile manufacturing", 98m, "Permitted"), new("Other income awaiting classification", 2m, "Doubtful")],
        "GZCM" => [new("Cement manufacturing", 100m, "Permitted")],
        _ => []
    };
    public static Stock? FindStock(string? ticker) => SampleData.Stocks.FirstOrDefault(
        stock => stock.Ticker == ticker && ReviewTickers.Contains(stock.Ticker));
}
