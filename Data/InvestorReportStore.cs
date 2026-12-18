using System.Data;
using Microsoft.Data.SqlClient;

namespace Mizan.Data;

public sealed record ReportEntry(int Id, string Type, string Include, DateTime CreatedAt, string Scope, string Target);
public sealed record ReportTarget(int Id, string Name, string? Ticker = null);
public sealed record ReportChoices(IReadOnlyList<ReportEntry> History, IReadOnlyDictionary<string, IReadOnlyList<ReportTarget>> Targets);
public sealed record ReportStock(int Id, string Ticker, string Company, string Status, decimal? Quantity, decimal? Price,
    decimal? Value, DateTime? ScreenedAt, string? Reason, string? Standard, string? Version);
public sealed record ReportRule(string Metric, decimal Measured, string Operator, decimal Threshold, bool Passed, string Unit);
public sealed record ReportActivity(string Name, string Description, decimal Share, string Classification);
public sealed record ReportDocument(ReportEntry Entry, IReadOnlyList<ReportStock> Stocks,
    ILookup<int, ReportRule> Rules, ILookup<int, ReportActivity> Activities);

public sealed class InvestorReportStore(IConfiguration configuration)
{
    private readonly string? connectionString = configuration.GetConnectionString("Mizan");

    public async Task<ReportChoices> LoadAsync(int investorId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Command(connection, "dbo.InvestorReports", investorId);
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        var history = new List<ReportEntry>();
        while (await reader.ReadAsync(cancellationToken)) history.Add(ReadEntry(reader));

        var targets = new Dictionary<string, IReadOnlyList<ReportTarget>>
        {
            ["Portfolio"] = await ReadTargetsAsync(reader, false, cancellationToken),
            ["Stock"] = await ReadTargetsAsync(reader, true, cancellationToken),
            ["Company"] = await ReadTargetsAsync(reader, false, cancellationToken)
        };
        return new(history, targets);
    }

    public async Task<int> CreateAsync(int investorId, string scope, int target, string type, string include,
        Guid requestId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Command(connection, "dbo.InvestorCreateReport", investorId);
        var parameter = scope switch
        {
            "Portfolio" => "@PortfolioId",
            "Stock" => "@StockId",
            "Company" => "@CompanyId",
            _ => throw new ArgumentOutOfRangeException(nameof(scope))
        };
        command.Parameters.Add(parameter, SqlDbType.Int).Value = target;
        command.Parameters.Add("@ReportType", SqlDbType.NVarChar, 30).Value = type;
        command.Parameters.Add("@Include", SqlDbType.NVarChar, 40).Value = include;
        command.Parameters.Add("@RequestId", SqlDbType.UniqueIdentifier).Value = requestId;
        await connection.OpenAsync(cancellationToken);
        return (int)(await command.ExecuteScalarAsync(cancellationToken))!;
    }

    public async Task<ReportDocument?> DocumentAsync(int investorId, int reportId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Command(connection, "dbo.InvestorReportData", investorId);
        command.Parameters.Add("@ReportId", SqlDbType.Int).Value = reportId;
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken)) return null;
        var entry = ReadEntry(reader);

        var stocks = new List<ReportStock>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
        {
            stocks.Add(new(reader.GetInt32("stock_id"), reader.GetString("ticker"), reader.GetString("company"),
                reader.GetString("current_status"), DecimalOrNull(reader, "quantity"), DecimalOrNull(reader, "price"),
                DecimalOrNull(reader, "market_value"), reader.IsDBNull("evaluated_at") ? null : reader.GetDateTime("evaluated_at"),
                TextOrNull(reader, "reason_summary"), TextOrNull(reader, "standard"), TextOrNull(reader, "version")));
        }

        var rules = new List<(int StockId, ReportRule Value)>();
        if (await reader.NextResultAsync(cancellationToken))
        {
            while (await reader.ReadAsync(cancellationToken))
            {
                rules.Add((reader.GetInt32("stock_id"), new(reader.GetString("metric"), reader.GetDecimal("measured_value"),
                    reader.GetString("operator"), reader.GetDecimal("threshold"), reader.GetBoolean("passed"), reader.GetString("unit"))));
            }
        }

        var activities = new List<(int StockId, ReportActivity Value)>();
        if (await reader.NextResultAsync(cancellationToken))
        {
            while (await reader.ReadAsync(cancellationToken))
            {
                activities.Add((reader.GetInt32("stock_id"), new(reader.GetString("name"), reader.GetString("description"),
                    reader.GetDecimal("revenue_share"), reader.GetString("classification"))));
            }
        }

        return new(entry, stocks, rules.ToLookup(rule => rule.StockId, rule => rule.Value),
            activities.ToLookup(activity => activity.StockId, activity => activity.Value));
    }

    private static async Task<IReadOnlyList<ReportTarget>> ReadTargetsAsync(SqlDataReader reader, bool stock, CancellationToken cancellationToken)
    {
        var targets = new List<ReportTarget>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
        {
            var name = reader.GetString(1);
            targets.Add(stock ? new(reader.GetInt32(0), $"{name} · {reader.GetString("company")}", name)
                : new(reader.GetInt32(0), name));
        }
        return targets;
    }

    private static ReportEntry ReadEntry(SqlDataReader reader) => new(reader.GetInt32("report_id"),
        reader.GetString("report_type"), reader.GetString("filter_parameters"), reader.GetDateTime("generated_at"),
        reader.GetString("scope"), reader.GetString("target"));

    private static decimal? DecimalOrNull(SqlDataReader reader, string name) =>
        reader.IsDBNull(name) ? null : reader.GetDecimal(name);

    private static string? TextOrNull(SqlDataReader reader, string name) =>
        reader.IsDBNull(name) ? null : reader.GetString(name);

    private static SqlCommand Command(SqlConnection connection, string procedure, int investorId)
    {
        var command = new SqlCommand(procedure, connection) { CommandType = CommandType.StoredProcedure };
        command.Parameters.Add("@InvestorId", SqlDbType.Int).Value = investorId;
        return command;
    }
}
