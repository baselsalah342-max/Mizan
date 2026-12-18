using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;
using Mizan.Data;

namespace Mizan.Accounts;

public static class AccountAccess
{
    public const string Investor = "Investor";
    public const string Analyst = "Sharia Analyst";
    public const string Admin = "Admin";
    public static IReadOnlyList<string> Roles { get; } = [Investor, Analyst, Admin];

    public static string Home(ClaimsPrincipal principal) =>
        principal.IsInRole(Admin) ? "/Admin/Index" :
        principal.IsInRole(Analyst) ? "/Analyst/Queue" : "/Investor/Index";

    public static int UserId(ClaimsPrincipal principal) => int.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)!);

    public static bool CanSignIn(Account account) =>
        account.Status == "Active" && Roles.Contains(account.Role) && !account.PasswordHash.StartsWith('!');

    public static bool Verify(IPasswordHasher<string> hasher, string hash, string password)
    {
        try { return hasher.VerifyHashedPassword("", hash, password) != PasswordVerificationResult.Failed; }
        catch (FormatException) { return false; }
    }

    public static ClaimsPrincipal Principal(Account account)
    {
        Claim[] claims =
        [
            new(ClaimTypes.NameIdentifier, account.Id.ToString()),
            new(ClaimTypes.Name, account.Name),
            new(ClaimTypes.Role, account.Role),
            new("mizan:credential", Stamp(account.PasswordHash))
        ];
        return new(new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme));
    }

    public static bool IsCurrent(ClaimsPrincipal principal, Account account) =>
        CanSignIn(account) && principal.IsInRole(account.Role)
        && principal.FindFirstValue("mizan:credential") == Stamp(account.PasswordHash);

    private static string Stamp(string passwordHash) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(passwordHash)));
}

public sealed class AccountCookieEvents(AccountStore accounts, ILogger<AccountCookieEvents> logger) : CookieAuthenticationEvents
{
    public override async Task ValidatePrincipal(CookieValidatePrincipalContext context)
    {
        var principal = context.Principal;
        if (accounts.Configured && principal is not null && int.TryParse(principal.FindFirstValue(ClaimTypes.NameIdentifier), out var id))
        {
            try
            {
                var account = await accounts.FindByIdAsync(id, context.HttpContext.RequestAborted);
                if (account is not null && AccountAccess.IsCurrent(principal, account))
                {
                    if (principal.Identity?.Name != account.Name)
                    {
                        context.ReplacePrincipal(AccountAccess.Principal(account));
                        context.ShouldRenew = true;
                    }
                    return;
                }
            }
            catch (SqlException exception)
            {
                logger.LogWarning("Session validation unavailable (SQL error {Number}).", exception.Number);
                context.RejectPrincipal();
                return;
            }
        }

        context.RejectPrincipal();
        await context.HttpContext.SignOutAsync();
    }

    public override Task RedirectToAccessDenied(RedirectContext<CookieAuthenticationOptions> context)
    {
        context.Response.StatusCode = StatusCodes.Status403Forbidden;
        return context.Response.WriteAsync("Your account does not have access to this workspace.");
    }
}

public sealed class AccountPasswords(IPasswordHasher<string> hasher)
{
    // The unknown-user path also performs password verification.
    private readonly string unknownAccountHash = hasher.HashPassword("", Guid.NewGuid().ToString("N"));

    public string Hash(string password) => hasher.HashPassword("", password);

    public bool Matches(Account? account, string password)
    {
        var eligible = account is not null && AccountAccess.CanSignIn(account);
        return AccountAccess.Verify(hasher, eligible ? account!.PasswordHash : unknownAccountHash, password) && eligible;
    }
}
