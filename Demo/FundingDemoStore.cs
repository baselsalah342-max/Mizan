namespace Mizan.Demo;

public record FundingDemo(string Method, string? ReceiptState, string Outcome);

// Demo state lasts until the app restarts. Access is synchronized because
// ASP.NET Core session writes do not serialize concurrent requests.
public sealed class FundingDemoStore
{
    private readonly object gate = new();
    private readonly Dictionary<string, FundingDemo> fundingBySession = new();

    public FundingDemo? Get(string sessionId)
    {
        lock (gate) return fundingBySession.GetValueOrDefault(sessionId);
    }

    public FundingDemo Start(string sessionId, string method, string? receiptState)
    {
        lock (gate)
        {
            var existing = fundingBySession.GetValueOrDefault(sessionId);
            if (existing is not null) return existing;
            var funding = new FundingDemo(method, receiptState, "Pending");
            fundingBySession[sessionId] = funding;
            return funding;
        }
    }

    public bool Transition(string sessionId, string outcome)
    {
        lock (gate)
        {
            var funding = fundingBySession.GetValueOrDefault(sessionId);
            if (funding is null || funding.Outcome != "Pending" || outcome is not ("Confirmed" or "Failed")) return false;
            fundingBySession[sessionId] = funding with { Outcome = outcome };
            return true;
        }
    }
}
