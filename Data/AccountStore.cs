using System.Data;
using Microsoft.Data.SqlClient;

namespace Mizan.Data;

public sealed record Account(int Id, string Email, string Name, string Role, string Status, string PasswordHash);
public sealed record ManagedAccount(int Id, string Email, string Name, string Role, string Status, string? Risk, DateTime Created);

public sealed class AccountStore(IConfiguration configuration)
{
    private readonly string? connectionString = configuration.GetConnectionString("Mizan");
    public bool Configured => !string.IsNullOrWhiteSpace(connectionString);

    public Task<Account?> FindByEmailAsync(string email, CancellationToken cancellationToken) =>
        FindAsync(Text("@Email", 254, NormalizeEmail(email)), cancellationToken);

    public Task<Account?> FindByIdAsync(int id, CancellationToken cancellationToken) =>
        FindAsync(Number("@UserId", id), cancellationToken);

    public Task RegisterInvestorAsync(string name, string email, string hash, string? risk, CancellationToken cancellationToken) =>
        ExecuteAsync("dbo.AccountRegisterInvestor", cancellationToken, Text("@FullName", 100, name), Text("@Email", 254, email),
            Text("@PasswordHash", 512, hash), Text("@RiskLevel", 6, risk));

    public Task ProvisionAsync(int actorId, string name, string email, string hash, string role, CancellationToken cancellationToken) =>
        ExecuteAsync("dbo.AccountProvision", cancellationToken, Number("@ActorId", actorId), Text("@FullName", 100, name),
            Text("@Email", 254, email), Text("@PasswordHash", 512, hash), Text("@Role", 20, role));

    public Task BootstrapAdminAsync(string name, string email, string hash, CancellationToken cancellationToken) =>
        ExecuteAsync("dbo.AccountBootstrapAdmin", cancellationToken, Text("@FullName", 100, name), Text("@Email", 254, email),
            Text("@PasswordHash", 512, hash));

    public Task ChangePasswordAsync(Account account, string newHash, CancellationToken cancellationToken) =>
        ExecuteAsync("dbo.AccountChangePassword", cancellationToken, Number("@UserId", account.Id),
            Text("@CurrentHash", 512, account.PasswordHash), Text("@NewHash", 512, newHash));

    public async Task<IReadOnlyList<ManagedAccount>> ListUsersAsync(int actor, string? search, string? role, string? status, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, "dbo.AdminUsers", Number("@ActorId", actor),
            Text("@Search", 254, search ?? ""), Text("@Role", 20, role), Text("@Status", 12, status));
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        var users = new List<ManagedAccount>();
        while (await reader.ReadAsync(cancellationToken))
            users.Add(new(reader.GetInt32(0), reader.GetString(1), reader.GetString(4), reader.GetString(2),
                reader.GetString(3), reader.IsDBNull(5) ? null : reader.GetString(5), reader.GetDateTime(6)));
        return users;
    }

    public Task SuspendAsync(int actor, int id, CancellationToken cancellationToken) =>
        ExecuteAsync("dbo.AccountSuspend", cancellationToken, Number("@ActorId", actor), Number("@UserId", id));

    public Task EditUserAsync(int actor, ManagedAccount account, CancellationToken cancellationToken) =>
        ExecuteAsync("dbo.AdminEditUser", cancellationToken, Number("@ActorId", actor), Number("@UserId", account.Id),
            Text("@FullName", 100, account.Name), Text("@Role", 20, account.Role), Text("@Status", 12, account.Status),
            Text("@RiskLevel", 6, account.Risk), Text("@Email", 254, account.Email));

    private async Task<Account?> FindAsync(SqlParameter parameter, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, "dbo.AccountFind", parameter);
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        return await reader.ReadAsync(cancellationToken)
            ? new(reader.GetInt32(0), reader.GetString(1), reader.GetString(2), reader.GetString(3), reader.GetString(4), reader.GetString(5))
            : null;
    }

    private async Task ExecuteAsync(string procedure, CancellationToken cancellationToken, params SqlParameter[] parameters)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, procedure, parameters);
        await connection.OpenAsync(cancellationToken);
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public static string NormalizeEmail(string email) => email.Trim().ToLowerInvariant();

    private static SqlCommand Procedure(SqlConnection connection, string name, params SqlParameter[] parameters)
    {
        var command = new SqlCommand(name, connection) { CommandType = CommandType.StoredProcedure };
        command.Parameters.AddRange(parameters);
        return command;
    }

    private static SqlParameter Number(string name, int value) => new(name, SqlDbType.Int) { Value = value };
    private static SqlParameter Text(string name, int size, string? value) =>
        new(name, SqlDbType.NVarChar, size) { Value = (object?)value ?? DBNull.Value };
}
