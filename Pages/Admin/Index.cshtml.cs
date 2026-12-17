using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Mizan.Pages.Admin;

public class IndexModel : PageModel
{
    public int RegisteredUsers => UsersFixtures.Users.Count;
    public int Companies => CompaniesFixtures.Companies.Count(company => company.State == "Active");
    public int ListedStocks => StocksFixtures.Listings.Count;
    public int SuspendedUsers => UsersFixtures.Users.Count(user => user.Status == "Suspended");
    public IReadOnlyList<ScreeningActivity> Activity => AdminAnalyticsPreviewData.Activity;
}

public record ScreeningActivity(string Month, int Compliant, int UnderReview);

// Fictional trend and quote warning; the sample listings do not define a freshness rule.
public static class AdminAnalyticsPreviewData
{
    public const int IllustrativeStaleQuotes = 2;
    public static IReadOnlyList<ScreeningActivity> Activity { get; } = Array.AsReadOnly(new[]
    {
        new ScreeningActivity("Jul", 126, 18), new ScreeningActivity("Aug", 139, 20),
        new ScreeningActivity("Sep", 146, 22), new ScreeningActivity("Oct", 158, 24),
        new ScreeningActivity("Nov", 169, 26), new ScreeningActivity("Dec", 182, 28)
    });
}
