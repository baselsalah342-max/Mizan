using System.Data;
using Microsoft.Data.SqlClient;

namespace Mizan.Data;

public sealed record StockListRow(string Ticker, string Company, string Sector, string Status,
    decimal? Price, decimal? Change, int Passed, int RuleCount);

public sealed record StockFilter(int Id, string Name);

public sealed record StockPage(IReadOnlyList<StockListRow> Rows, int Total,
    IReadOnlyList<StockFilter> Sectors, IReadOnlyList<StockFilter> Standards);

public sealed record StockRule(string Name, string Unit, decimal Measured, string Operator, decimal Threshold, bool Passed);

public sealed record StockActivity(string Name, string Description, decimal Share, string Classification);

public sealed record StockRuling(string Scholar, string Decision, string Justification, DateTime DecidedAt);

public sealed record ScreenedStock(string Ticker, string Company, string Sector, string Status,
    decimal? Price, DateTime? QuotedAt, DateTime? EvaluatedAt, string? AutomatedOutcome, string? Reason,
    string? Standard, string? StandardVersion, DateTime? PeriodEnd, int? StatementVersion,
    IReadOnlyList<StockRule> Rules, IReadOnlyList<StockActivity> Activities, IReadOnlyList<StockRuling> Rulings);

public sealed class StockCatalog(IConfiguration configuration)
{
    public const int PageSize = 20;
    public const int MaxPage = 100000;

    private readonly string? connectionString = configuration.GetConnectionString("Mizan");

    public bool Enabled => !string.IsNullOrWhiteSpace(connectionString);

    public async Task<StockPage> SearchAsync(string? search, int? sectorId, string? status,
        int? standardId, int page, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = new SqlCommand("dbo.StockScreener", connection) { CommandType = CommandType.StoredProcedure };
        command.Parameters.Add("@Search", SqlDbType.NVarChar, 150).Value = (object?)search ?? DBNull.Value;
        command.Parameters.Add("@SectorId", SqlDbType.Int).Value = (object?)sectorId ?? DBNull.Value;
        command.Parameters.Add("@Status", SqlDbType.NVarChar, 20).Value = (object?)status ?? DBNull.Value;
        command.Parameters.Add("@StandardId", SqlDbType.Int).Value = (object?)standardId ?? DBNull.Value;
        command.Parameters.Add("@Page", SqlDbType.Int).Value = page;
        command.Parameters.Add("@PageSize", SqlDbType.Int).Value = PageSize;

        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        var rows = new List<StockListRow>();
        var total = 0;
        while (await reader.ReadAsync(cancellationToken))
        {
            rows.Add(new(reader.GetString(1), reader.GetString(2), reader.GetString(3), reader.GetString(7),
                DecimalOrNull(reader, 8), DecimalOrNull(reader, 10), reader.GetInt32(11), reader.GetInt32(12)));
            total = reader.GetInt32(13);
        }

        var sectors = new List<StockFilter>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            sectors.Add(new(reader.GetInt32(0), reader.GetString(1)));

        var standards = new List<StockFilter>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            standards.Add(new(reader.GetInt32(0), $"{reader.GetString(1)} v{reader.GetString(2)}"));

        return new(rows, total, sectors, standards);
    }

    public async Task<ScreenedStock?> DetailsAsync(string ticker, int? standardId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = new SqlCommand("dbo.StockDetails", connection) { CommandType = CommandType.StoredProcedure };
        command.Parameters.Add("@Ticker", SqlDbType.NVarChar, 16).Value = ticker;
        command.Parameters.Add("@StandardId", SqlDbType.Int).Value = (object?)standardId ?? DBNull.Value;

        try
        {
            await connection.OpenAsync(cancellationToken);
            await using var reader = await command.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken)) return null;

            var rules = new List<StockRule>();
            var activities = new List<StockActivity>();
            var rulings = new List<StockRuling>();
            var stock = new ScreenedStock(reader.GetString(1), reader.GetString(3), reader.GetString(4),
                TextOrNull(reader, 11) ?? reader.GetString(5), DecimalOrNull(reader, 6), DateOrNull(reader, 7),
                DateOrNull(reader, 9), TextOrNull(reader, 10), TextOrNull(reader, 12), TextOrNull(reader, 13),
                TextOrNull(reader, 14), DateOrNull(reader, 16), reader.IsDBNull(17) ? null : reader.GetInt32(17),
                rules, activities, rulings);

            await reader.NextResultAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
                rules.Add(new(reader.GetString(1), reader.GetString(2), reader.GetDecimal(3), reader.GetString(4),
                    reader.GetDecimal(5), reader.GetBoolean(6)));

            await reader.NextResultAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
                activities.Add(new(reader.GetString(1), reader.GetString(2), reader.GetDecimal(3), reader.GetString(4)));

            await reader.NextResultAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
                rulings.Add(new(reader.GetString(1), reader.GetString(2), reader.GetString(3), reader.GetDateTime(4)));
            return stock;
        }
        catch (SqlException exception) when (exception.Number == 51004)
        {
            return null;
        }
    }

    private static decimal? DecimalOrNull(SqlDataReader reader, int column) =>
        reader.IsDBNull(column) ? null : reader.GetDecimal(column);

    private static DateTime? DateOrNull(SqlDataReader reader, int column) =>
        reader.IsDBNull(column) ? null : reader.GetDateTime(column);

    private static string? TextOrNull(SqlDataReader reader, int column) =>
        reader.IsDBNull(column) ? null : reader.GetString(column);
}
