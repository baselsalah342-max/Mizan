namespace Mizan.Demo;

public record SampleAlert(int Id, string Ticker, int PortfolioId, string Portfolio, string Before, string After, string Raised, string State);
public static class AlertFixtures
{
    public static readonly SampleAlert[] All = [
        new(1,"LXTL",1,"Long-term growth","Compliant","Under review","8 Dec 2026","Open"),
        new(2,"CLOG",2,"Retirement 2040","Compliant","Non-compliant","3 Dec 2026","Open"),
        new(3,"AMBK",2,"Retirement 2040","Under review","Non-compliant","28 Nov 2026","Open"),
        new(4,"GZCM",1,"Long-term growth","Under review","Compliant","20 Nov 2026","Handled"),
        new(5,"SPHM",2,"Retirement 2040","Under review","Compliant","18 Nov 2026","Dismissed")];
}
