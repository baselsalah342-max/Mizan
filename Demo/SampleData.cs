namespace Mizan.Demo;

public record Stock(string Ticker, string Company, string Sector, string Status, decimal Price);
public record ScreeningRule(string Name, decimal Measured, decimal Limit)
{
    public bool Passes => Measured <= Limit;
}
public static class SampleData
{
    public static readonly Stock[] Stocks = [
        new("NDFD", "Nile Delta Foods", "Food and beverage", "Compliant", 48.20m),
        new("CLOG", "Cairo Logistics", "Transport", "Non-compliant", 22.75m),
        new("LXTL", "Luxor Textiles", "Textiles", "Under review", 15.30m),
        new("GZCM", "Giza Cement", "Building materials", "Compliant", 74.85m),
        new("SPHM", "Sinai Pharma", "Healthcare", "Compliant", 131.40m),
        new("DNRG", "Delta Energy", "Energy", "Compliant", 9.88m),
        new("AMBK", "Alexandria Merchant Bank", "Banks", "Non-compliant", 36.10m),
        new("MBRW", "Memphis Brewing", "Beverages", "Non-compliant", 61m)];
    public static ScreeningRule[] Rules(string ticker) => [
        new("Interest-bearing debt to market cap", ticker switch { "CLOG" => 21m, "LXTL" => 33.5m, "AMBK" => 38m, "MBRW" => 42m, _ => 18m }, 30m),
        new("Interest-bearing deposits to market cap", ticker == "CLOG" ? 6.5m : ticker == "AMBK" ? 45m : 9m, 30m),
        new("Non-compliant income to revenue", ticker switch { "CLOG" => 1.8m, "AMBK" => 81m, "MBRW" => 64m, _ => 2.1m }, 5m),
        new("Liquid assets to total assets", ticker == "CLOG" ? 74.2m : 41m, 70m)];
}
