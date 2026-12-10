using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages;

public class IndexModel : PageModel
{
    public Stock ExampleStock => SampleData.Stocks.Single(stock => stock.Ticker == "NDFD");
    public IReadOnlyList<ScreeningRule> ExampleRules => SampleData.Rules(ExampleStock.Ticker);
}
