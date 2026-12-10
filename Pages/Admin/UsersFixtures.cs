namespace Mizan.Pages.Admin;

public record PreviewUser(int Id, string Name, string Email, string Role, string Status, DateOnly Created);

public static class UsersFixtures
{
    public static IReadOnlyList<string> Roles { get; } = Array.AsReadOnly(new[] { "Investor", "Sharia analyst", "Administrator" });
    public static IReadOnlyList<PreviewUser> Users { get; } = Array.AsReadOnly(new[] {
        new PreviewUser(1, "Mariam Hassan", "mariam.hassan@example.com", "Investor", "Active", new(2026, 3, 14)),
        new PreviewUser(2, "Omar Farouk", "omar.farouk@example.com", "Sharia analyst", "Active", new(2026, 2, 2)),
        new PreviewUser(3, "Dina Samir", "dina.samir@example.com", "Sharia analyst", "Active", new(2026, 2, 2)),
        new PreviewUser(4, "Karim Nabil", "karim.nabil@example.com", "Investor", "Suspended", new(2026, 7, 9)),
        new PreviewUser(5, "Salma Adel", "salma.adel@example.com", "Administrator", "Active", new(2026, 1, 12))
    });
}
