using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
namespace Mizan.Demo;
// These workspaces demonstrate fictional roles; they are never authentication.
public sealed class DevelopmentPreviewFilter : IAsyncPageFilter
{
    public Task OnPageHandlerSelectionAsync(PageHandlerSelectedContext context) => Task.CompletedTask;
    public async Task OnPageHandlerExecutionAsync(PageHandlerExecutingContext context, PageHandlerExecutionDelegate next)
    {
        var path = context.HttpContext.Request.Path;
        string[] areas = ["/Investor", "/Stocks", "/Portfolios", "/Alerts", "/Reports", "/Analyst", "/Admin"];
        if (!context.HttpContext.RequestServices.GetRequiredService<IWebHostEnvironment>().IsDevelopment()
            && areas.Any(area => path.StartsWithSegments(area))) { context.Result = new NotFoundResult(); return; }
        await next();
    }
}
