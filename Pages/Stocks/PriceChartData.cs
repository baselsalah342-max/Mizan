namespace Mizan.Pages.Stocks;

// Deterministic teaching examples; these are not market prices or actual trades.
public record DemoCandle(DateTime Date, decimal Open, decimal High, decimal Low, decimal Close);
public record DemoTrade(int CandleIndex, string Type);
public record DemoPriceChart(IReadOnlyList<DemoCandle> Candles, IReadOnlyList<DemoTrade> Trades);

public static class PriceChartData
{
    public static readonly string[] Ranges = ["1D", "1M", "1Y"];
    public static bool Supported(string ticker) => ticker is "NDFD" or "GZCM";

    public static DemoPriceChart Create(string ticker, string range)
    {
        var end = new DateTime(2026, 12, 8, 15, 30, 0);
        var count = range == "1Y" ? 12 : range == "1M" ? 31 : 24;
        var candles = new List<DemoCandle>();
        for (var i = 0; i < count; i++)
        {
            var date = range switch { "1D" => end.AddMinutes((i - count + 1) * 15), "1Y" => end.AddMonths(i - count + 1), _ => end.AddDays(i - count + 1) };
            var basis = (ticker == "NDFD" ? 44m : 68m) + i * 0.16m + (i % 4 - 2) * 0.30m;
            var open = Math.Round(basis, 2);
            var close = Math.Round(basis + (i % 3 == 0 ? -0.60m : 0.55m), 2);
            if (i == count - 1) close = ticker == "NDFD" ? 48.20m : 74.85m;
            candles.Add(new(date, open, Math.Max(open, close) + 0.45m, Math.Min(open, close) - 0.40m, close));
        }
        return new(candles, [new(count / 3, "Buy"), new(count * 2 / 3, "Sell")]);
    }
}
