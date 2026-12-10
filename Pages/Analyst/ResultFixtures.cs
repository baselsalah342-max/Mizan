using System.Collections.Immutable;
using Mizan.Demo;

namespace Mizan.Pages.Analyst;

public sealed record EarlierRuling(string Analyst, string Decision, DateOnly Date);
public sealed record ManualStatement(string Id, string Ticker, string Label, DateOnly Submitted, string By);
public sealed record ManualRun(string Ticker, string By, DateOnly Date);

// Fictional review history; shared rules and activities supply the current result details.
public static class ResultFixtures
{
    public const int WaitingDays = 6;
    public const int RuledThisWeek = 0;
    public static DateTime QuoteDate { get; } = new(2026, 12, 8, 15, 30, 0);
    public static DateOnly ScreenedDate(string ticker) => RecentRuns.FirstOrDefault(run => run.Ticker == ticker)?.Date ?? new DateOnly(2026, 12, 8);
    public const string Standard = "AAOIFI v2024";
    public const string StandardId = "aaoifi-2024";
    public static ImmutableArray<string> ReviewTickers { get; } = ["CLOG", "LXTL", "GZCM"];
    public static ImmutableArray<ManualStatement> Statements { get; } = StatementFixtures.Rows
        .Where(statement => statement.IsCurrent && ReviewTickers.Contains(statement.Ticker))
        .Select(statement => new ManualStatement(statement.Id, statement.Ticker,
            $"FY{statement.PeriodEnd.Year}, version {statement.Version}", statement.Submitted, statement.SubmittedBy))
        .ToImmutableArray();
    public static ImmutableArray<ManualRun> RecentRuns { get; } = [
        new("CLOG", "Omar Farouk", new(2026, 12, 6)),
        new("LXTL", "Omar Farouk", new(2026, 12, 5)),
        new("GZCM", "Dina Samir", new(2026, 11, 30))];
    public static ImmutableArray<EarlierRuling> EarlierRulings(string ticker) => ticker == "CLOG"
        ? [new("Omar Farouk", "Kept under review: awaiting FY2026 Q3 figures", new(2026, 9, 14))]
        : [];
    public static ImmutableArray<CompanyActivity> Activities(string ticker) =>
        ActivitiesFixtures.Rows.Where(activity => activity.Ticker == ticker).ToImmutableArray();
    public static Stock? FindStock(string? ticker) => SampleData.Stocks.FirstOrDefault(
        stock => string.Equals(stock.Ticker, ticker, StringComparison.OrdinalIgnoreCase));
}
