namespace Mizan.Pages.Admin;

public record PreviewStandard(string Name, string Version, string State);
public record PreviewRuling(string Company, string Ruling, string Justification, string DecidedBy, DateOnly Date);

public static class StandardsFixtures
{
    public static IReadOnlyList<PreviewStandard> Standards { get; } = Array.AsReadOnly(new[] {
        new PreviewStandard("AAOIFI", "2024", "Active"),
        new PreviewStandard("AAOIFI", "2021", "Inactive"),
        new PreviewStandard("Pilot screen", "1", "Inactive")
    });
    // Review is the latest manual ruling; the shared automated screen remains non-compliant.
    public static IReadOnlyList<PreviewRuling> Rulings { get; } = Array.AsReadOnly(new[] {
        new PreviewRuling("Cairo Logistics", "Kept under review", "Awaiting FY2026 Q3 figures.", "Omar Farouk", new(2026, 9, 14))
    });
    public static DateOnly RuleUpdated(string name) => name == "Liquid assets to total assets" ? new(2026, 2, 3) : new(2026, 1, 12);
}
