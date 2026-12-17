namespace Mizan.Demo;

// Fictional values used for both simulated extraction states.
public static class ReceiptPreviewData
{
    public const int Amount = 500;
    public const string Date = "8 Dec 2026";
    public const string Reference = "DEMO-1042";

    public static bool IsSupportedState(string? state) => state is "original" or "corrected";
}
