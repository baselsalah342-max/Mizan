namespace Mizan.Pages.Reports;

public static class ReportScope
{
    public static IReadOnlyList<string> Types { get; } = ["Compliance summary", "Stock detail"];
    public static IReadOnlyList<string> Scopes { get; } = ["Portfolio", "Stock", "Company"];
    public static IReadOnlyList<string> IncludeOptions { get; } = ["Rules and activities", "Summary only"];

    public static string Selection(string scope, int target) => $"{scope}:{target}";

    public static bool TryGetTarget(string scope, string? selection, out int target)
    {
        target = 0;
        var prefix = scope + ":";
        return Scopes.Contains(scope) && selection is not null && selection.StartsWith(prefix, StringComparison.Ordinal)
            && int.TryParse(selection.AsSpan(prefix.Length), out target) && target > 0;
    }
}
