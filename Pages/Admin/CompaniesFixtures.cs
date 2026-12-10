using Mizan.Demo;

namespace Mizan.Pages.Admin;

public record PreviewCompany(string Name, string Sector, int Stocks, string State);
public record PreviewSector(string Name, int Companies, string State);

public static class CompaniesFixtures
{
    public static IReadOnlyList<PreviewCompany> Companies { get; } = Array.AsReadOnly(
        SampleData.Stocks.Select(x => new PreviewCompany(x.Company, x.Sector, 1, "Active"))
            .Append(new("Delta Energy Co.", "Energy", 0, "Merged into Delta Energy")).ToArray());
    public static IReadOnlyList<PreviewSector> Sectors { get; } = Array.AsReadOnly(
        Companies.Where(x => x.State == "Active").GroupBy(x => x.Sector)
            .Select(x => new PreviewSector(x.Key, x.Count(), "Active"))
            .Append(new("Energy and utilities", 0, "Merged into Energy")).ToArray());
}
