using Mizan.Demo;
namespace Mizan.Pages.Reports;
public record ScopeTarget(string Id, string Name);
// A single scope and one target prevent reports from mixing unrelated portfolios or companies.
public static class ReportScope
{
    public static readonly string[] Types = ["Compliance summary", "Stock detail"];
    public static readonly string[] Scopes = ["Portfolio", "Stock", "Company"];
    public static ScopeTarget[] Targets(string scope) => scope switch
    {
        "Portfolio" => [new("1","Long-term growth"),new("2","Retirement 2040"),new("3","Short-term ideas")],
        "Stock" => SampleData.Stocks.Select(s => new ScopeTarget(s.Ticker,$"{s.Company} ({s.Ticker})")).ToArray(),
        "Company" => SampleData.Stocks.Select(s => new ScopeTarget(s.Ticker,s.Company)).ToArray(),
        _ => []
    };
    public static bool IsValid(string? scope, string? target) => scope is not null && Scopes.Contains(scope) && Targets(scope).Any(t => t.Id == target);
}
