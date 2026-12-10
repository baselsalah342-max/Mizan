namespace Mizan.Demo;
public record Stock(string Ticker, string Company, string Sector, string Status, decimal Price);
public record ScreeningRule(string Name, decimal Measured, decimal Limit);
public static class SampleData
{
    public static readonly Stock[] Stocks = [
        new("NDFD", "Nile Delta Foods", "Food and beverage", "Compliant", 48.20m),
        new("CLOG", "Cairo Logistics", "Transport", "Non-compliant", 22.75m),
        new("LXTL", "Luxor Textiles", "Textiles", "Under review", 15.30m),
        new("GZCM", "Giza Cement", "Materials", "Compliant", 74.85m),
        new("SPHM", "Sinai Pharma", "Healthcare", "Compliant", 131.40m),
        new("DNRG", "Delta Energy", "Energy", "Compliant", 9.88m),
        new("AMBK", "Alexandria Merchant Bank", "Financial services", "Non-compliant", 31.20m)];
    public static ScreeningRule[] Rules(string ticker) => [
        new("Interest-bearing debt to market cap", ticker == "CLOG" ? 34.2m : 18m, 30m),
        new("Interest-bearing deposits to market cap", 9m, 30m),
        new("Non-compliant income to revenue", 2.1m, 5m),
        new("Liquid assets to total assets", 41m, 70m)];
}
