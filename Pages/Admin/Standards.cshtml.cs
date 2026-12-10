using Microsoft.AspNetCore.Mvc.RazorPages;
using Mizan.Demo;

namespace Mizan.Pages.Admin;

public class StandardsModel : PageModel
{
    public IReadOnlyList<ScreeningRule> Rules { get; } = Array.AsReadOnly(SampleData.Rules("NDFD"));
}
