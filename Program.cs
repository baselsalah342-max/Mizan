using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Identity;
using Mizan.Accounts;
using Mizan.Data;
using Mizan.Demo;

var bootstrap = args is ["--bootstrap-admin"];
var builder = WebApplication.CreateBuilder(bootstrap ? [] : args);

builder.Services.AddRazorPages(options =>
{
    foreach (var folder in new[] { "/Investor", "/Stocks", "/Portfolios", "/Alerts", "/Reports" })
        options.Conventions.AuthorizeFolder(folder, AccountAccess.Investor);
    options.Conventions.AuthorizeFolder("/Analyst", AccountAccess.Analyst);
    options.Conventions.AuthorizeFolder("/Admin", AccountAccess.Admin);
    options.Conventions.AuthorizePage("/Account/Logout");
    options.Conventions.AuthorizePage("/Account/ChangePassword");
});

builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(options =>
{
    options.LoginPath = "/Account/Login";
    options.Cookie.Name = "Mizan.Account";
    options.Cookie.HttpOnly = true;
    options.Cookie.SecurePolicy = builder.Environment.IsDevelopment() ? CookieSecurePolicy.SameAsRequest : CookieSecurePolicy.Always;
    options.Cookie.SameSite = SameSiteMode.Lax;
    options.ExpireTimeSpan = TimeSpan.FromHours(8);
    options.SlidingExpiration = false;
    options.EventsType = typeof(AccountCookieEvents);
});

builder.Services.AddAuthorization(options =>
{
    foreach (var role in AccountAccess.Roles)
        options.AddPolicy(role, policy => policy.RequireAuthenticatedUser().RequireRole(role));
});

builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddPolicy("account-forms", context => RateLimitPartition.GetFixedWindowLimiter(
        context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = 60,
            Window = TimeSpan.FromMinutes(1)
        }));
});

builder.Services.AddDistributedMemoryCache();
builder.Services.AddMemoryCache();
builder.Services.AddSession(options =>
{
    options.IdleTimeout = TimeSpan.FromHours(8);
    options.Cookie.HttpOnly = true;
    options.Cookie.IsEssential = true;
    options.Cookie.SecurePolicy = builder.Environment.IsDevelopment() ? CookieSecurePolicy.SameAsRequest : CookieSecurePolicy.Always;
});

builder.Services.AddSingleton<FundingDemoStore>();
builder.Services.AddSingleton<StockCatalog>();
builder.Services.AddSingleton<PortfolioStore>();
builder.Services.AddSingleton<InvestorAlertStore>();
builder.Services.AddHostedService<AlertArchiveService>();
builder.Services.AddSingleton<InvestorReportStore>();
builder.Services.AddSingleton<AccountStore>();
builder.Services.AddSingleton<StaffStore>();
builder.Services.AddSingleton<IPasswordHasher<string>, PasswordHasher<string>>();
builder.Services.AddSingleton<AccountPasswords>();
builder.Services.AddScoped<AccountCookieEvents>();

var app = builder.Build();
if (bootstrap)
{
    Environment.ExitCode = await AdminBootstrap.RunAsync(app.Services.GetRequiredService<AccountStore>(),
        app.Services.GetRequiredService<AccountPasswords>());
    return;
}

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error");
    app.UseHsts();
    app.UseHttpsRedirection();
}

app.UseStaticFiles();
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.UseSession();
app.MapRazorPages();
app.Run();
