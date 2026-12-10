using Mizan.Demo;

namespace Mizan.Pages.Stocks;


// Fictional activity breakdowns and daily movements supplement the shared stock fixtures.
public static class StockPreviewData
{
    public static bool Passes(ScreeningRule rule) => rule.Passes;

    public static decimal DailyChange(string ticker) => ticker switch
    {
        "NDFD" => 1.2m,
        "CLOG" => -0.6m,
        "SPHM" => 0.4m,
        "MBRW" => -0.3m,
        "AMBK" => -1.9m,
        "GZCM" => 2.3m,
        "DNRG" => 0.9m,
        _ => 0m
    };

    public static IReadOnlyList<CompanyActivity> Activities(string ticker) =>
        ActivitiesFixtures.Rows.Where(activity => activity.Ticker == ticker).ToArray();
}
