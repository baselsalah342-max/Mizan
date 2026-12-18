using System.Data;
using Microsoft.Data.SqlClient;

namespace Mizan.Data;

public sealed record InvestorAlert(int Id, string Ticker, string Company, int PortfolioId, string Portfolio,
    string Before, string After, DateTime RaisedAt, DateTime? HandledAt, DateTime? DismissedAt, DateTime? ArchivedAt);

public sealed record InvestorAlerts(IReadOnlyList<InvestorAlert> Rows, IReadOnlyDictionary<string, int> Counts);

public sealed class InvestorAlertStore(IConfiguration configuration)
{
    private readonly string? connectionString = configuration.GetConnectionString("Mizan");

    public async Task<InvestorAlerts> LoadAsync(int investorId, string state, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Command(connection, "dbo.InvestorAlerts", investorId, state);
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        var rows = new List<InvestorAlert>();
        while (await reader.ReadAsync(cancellationToken))
            rows.Add(new(reader.GetInt32("alert_id"), reader.GetString("ticker"), reader.GetString("company"),
                reader.GetInt32("portfolio_id"), reader.GetString("portfolio"), reader.GetString("previous_status"),
                reader.GetString("new_status"), reader.GetDateTime("created_at"),
                reader.IsDBNull("handled_at") ? null : reader.GetDateTime("handled_at"),
                reader.IsDBNull("dismissed_at") ? null : reader.GetDateTime("dismissed_at"),
                reader.IsDBNull("archived_at") ? null : reader.GetDateTime("archived_at")));

        var counts = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            counts[reader.GetString("state")] = reader.GetInt32("alert_count");

        return new(rows, counts);
    }

    public async Task SetStateAsync(int investorId, int alertId, string state, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Command(connection, "dbo.InvestorSetAlertState", investorId, state);
        command.Parameters.Add("@AlertId", SqlDbType.Int).Value = alertId;
        await connection.OpenAsync(cancellationToken);
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public async Task ArchiveDueAsync(CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(connectionString)) return;

        await using var connection = new SqlConnection(connectionString);
        await using var command = new SqlCommand("dbo.ArchiveDismissedAlerts", connection)
        {
            CommandType = CommandType.StoredProcedure
        };
        await connection.OpenAsync(cancellationToken);
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    private static SqlCommand Command(SqlConnection connection, string procedure, int investorId, string state)
    {
        var command = new SqlCommand(procedure, connection) { CommandType = CommandType.StoredProcedure };
        command.Parameters.Add("@InvestorId", SqlDbType.Int).Value = investorId;
        command.Parameters.Add("@State", SqlDbType.VarChar, 9).Value = state;
        return command;
    }
}
