using System.ComponentModel.DataAnnotations;
using System.Text;
using Microsoft.Data.SqlClient;
using Mizan.Data;

namespace Mizan.Accounts;

public static class AdminBootstrap
{
    public static async Task<int> RunAsync(AccountStore accounts, AccountPasswords passwords)
    {
        if (!accounts.Configured)
        {
            Console.Error.WriteLine("Set ConnectionStrings__Mizan before creating the first administrator.");
            return 1;
        }

        Console.Write("Administrator name: ");
        var name = Console.ReadLine()?.Trim() ?? "";
        Console.Write("Administrator email: ");
        var email = Console.ReadLine()?.Trim() ?? "";
        if (name.Length is < 2 or > 100 || email.Length > 254 || !new EmailAddressAttribute().IsValid(email))
        {
            Console.Error.WriteLine("Enter a valid name and email address.");
            return 1;
        }

        Console.Write("Password: ");
        var password = ReadPassword();
        Console.Write("Confirm password: ");
        if (password.Length is < 12 or > 128 || string.IsNullOrWhiteSpace(password) || password != ReadPassword())
        {
            Console.Error.WriteLine("Use a matching password with 12 to 128 characters.");
            return 1;
        }

        try
        {
            await accounts.BootstrapAdminAsync(name, email, passwords.Hash(password), CancellationToken.None);
            Console.WriteLine("Administrator created.");
            return 0;
        }
        catch (SqlException exception)
        {
            Console.Error.WriteLine(exception.Number switch
            {
                51120 => "The first administrator has already been created.",
                2601 or 2627 => "An account already uses that email address.",
                _ => $"Could not create administrator (SQL error {exception.Number})."
            });
            return 1;
        }
    }

    private static string ReadPassword()
    {
        if (Console.IsInputRedirected) return Console.ReadLine() ?? "";
        var password = new StringBuilder();
        while (true)
        {
            var key = Console.ReadKey(intercept: true);
            if (key.Key == ConsoleKey.Enter) break;
            if (key.Key == ConsoleKey.Backspace && password.Length > 0) password.Length--;
            else if (!char.IsControl(key.KeyChar)) password.Append(key.KeyChar);
        }
        Console.WriteLine();
        return password.ToString();
    }
}
