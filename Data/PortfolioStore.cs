using System.Data;
using Microsoft.Data.SqlClient;

namespace Mizan.Data;

public sealed record PortfolioSummary(int Id, string Name, DateTime CreatedAt, int HoldingCount,
    decimal Value, decimal? CompliantPercent, int UnpricedHoldings);

public sealed record PortfolioHolding(string Ticker, string Company, decimal Quantity, decimal AveragePrice,
    decimal? LatestPrice, decimal? Value, string Status);

public sealed record Trade(DateTime RecordedAt, string Ticker, string Type, decimal Quantity, decimal UnitPrice);
public sealed record TradeStock(int Id, string Ticker, string Status, decimal? LatestPrice);
public sealed record PortfolioDetails(int Id, string Name, DateTime CreatedAt, IReadOnlyList<PortfolioHolding> Holdings,
    IReadOnlyList<Trade> Trades, IReadOnlyList<TradeStock> Stocks)
{
    public decimal Value => Holdings.Sum(holding => holding.Value ?? 0);
    public decimal? CompliantPercent => Value == 0 ? null :
        Holdings.Where(holding => holding.Status == "Compliant").Sum(holding => holding.Value ?? 0) / Value * 100;
    public int UnpricedHoldings => Holdings.Count(holding => holding.LatestPrice is null);
    public DateTime EarliestTradeTime => Trades.Count == 0 ? CreatedAt : Trades[0].RecordedAt;
}

public sealed record HoldingStatus(string Status, int Count, decimal Value, int Unpriced, decimal PricedCost);
public sealed record AttentionHolding(int PortfolioId, string Portfolio, string Ticker, string Status, decimal? Value);
public sealed record PortfolioTrade(int PortfolioId, string Portfolio, Trade Trade);
public sealed record PortfolioDashboard(IReadOnlyList<PortfolioSummary> Portfolios, IReadOnlyList<HoldingStatus> Statuses,
    IReadOnlyList<AttentionHolding> Attention, IReadOnlyList<PortfolioTrade> Trades, int OpenAlerts);

public sealed class PortfolioStore(IConfiguration configuration)
{
    private readonly string? connectionString = configuration.GetConnectionString("Mizan");

    public async Task<IReadOnlyList<PortfolioSummary>> ListAsync(int investorId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, "dbo.InvestorPortfolios", investorId);
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        return await ReadSummariesAsync(reader, cancellationToken);
    }

    public async Task<int> CreateAsync(int investorId, string name, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, "dbo.InvestorCreatePortfolio", investorId);
        command.Parameters.Add("@Name", SqlDbType.NVarChar, 100).Value = name;
        await connection.OpenAsync(cancellationToken);
        return (int)(await command.ExecuteScalarAsync(cancellationToken))!;
    }

    public async Task<PortfolioDetails?> DetailsAsync(int investorId, int portfolioId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, "dbo.InvestorPortfolioDetails", investorId);
        command.Parameters.Add("@PortfolioId", SqlDbType.Int).Value = portfolioId;
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken)) return null;
        var name = reader.GetString("name");
        var created = reader.GetDateTime("created_at");

        var holdings = new List<PortfolioHolding>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
        {
            var quantity = reader.GetDecimal("quantity");
            if (quantity > 0)
                holdings.Add(new(reader.GetString("ticker"), reader.GetString("company"), quantity,
                    reader.GetDecimal("avg_purchase_price"), DecimalOrNull(reader, "latest_price"),
                    DecimalOrNull(reader, "market_value"), reader.GetString("current_status")));
        }

        var trades = new List<Trade>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            trades.Add(ReadTrade(reader));

        var stocks = new List<TradeStock>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            stocks.Add(new(reader.GetInt32("stock_id"), reader.GetString("ticker"), reader.GetString("current_status"),
                DecimalOrNull(reader, "price")));

        return new(portfolioId, name, created, holdings, trades, stocks);
    }

    public async Task RecordAsync(int investorId, int portfolioId, int stockId, string type, decimal quantity,
        decimal unitPrice, DateTime recordedAt, Guid requestId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, "dbo.InvestorRecordTransaction", investorId);
        command.Parameters.Add("@PortfolioId", SqlDbType.Int).Value = portfolioId;
        command.Parameters.Add("@StockId", SqlDbType.Int).Value = stockId;
        command.Parameters.Add("@Type", SqlDbType.VarChar, 4).Value = type;
        command.Parameters.Add(new SqlParameter("@Quantity", SqlDbType.Decimal) { Precision = 19, Scale = 4, Value = quantity });
        command.Parameters.Add(new SqlParameter("@UnitPrice", SqlDbType.Decimal) { Precision = 19, Scale = 4, Value = unitPrice });
        command.Parameters.Add(new SqlParameter("@TransactedAt", SqlDbType.DateTime2) { Scale = 0, Value = recordedAt });
        command.Parameters.Add("@RequestId", SqlDbType.UniqueIdentifier).Value = requestId;
        await connection.OpenAsync(cancellationToken);
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public async Task<PortfolioDashboard> DashboardAsync(int investorId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Procedure(connection, "dbo.InvestorDashboard", investorId);
        await connection.OpenAsync(cancellationToken);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        var portfolios = await ReadSummariesAsync(reader, cancellationToken);

        var statuses = new List<HoldingStatus>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            statuses.Add(new(reader.GetString("current_status"), reader.GetInt32("holding_count"),
                DecimalOrNull(reader, "market_value") ?? 0, reader.GetInt32("unpriced_holdings"),
                DecimalOrNull(reader, "priced_cost_basis") ?? 0));

        var attention = new List<AttentionHolding>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            attention.Add(new(reader.GetInt32("portfolio_id"), reader.GetString("portfolio"), reader.GetString("ticker"),
                reader.GetString("current_status"), DecimalOrNull(reader, "market_value")));

        var trades = new List<PortfolioTrade>();
        await reader.NextResultAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
            trades.Add(new(reader.GetInt32("portfolio_id"), reader.GetString("portfolio"), ReadTrade(reader)));

        await reader.NextResultAsync(cancellationToken);
        var openAlerts = await reader.ReadAsync(cancellationToken) ? reader.GetInt32("open_alerts") : 0;
        return new(portfolios, statuses, attention, trades, openAlerts);
    }

    private static async Task<List<PortfolioSummary>> ReadSummariesAsync(SqlDataReader reader, CancellationToken cancellationToken)
    {
        var rows = new List<PortfolioSummary>();
        while (await reader.ReadAsync(cancellationToken))
            rows.Add(new(reader.GetInt32("portfolio_id"), reader.GetString("name"), reader.GetDateTime("created_at"),
                reader.GetInt32("holding_count"), reader.GetDecimal("market_value"),
                DecimalOrNull(reader, "compliant_percent"), reader.GetInt32("unpriced_holdings")));
        return rows;
    }

    private static Trade ReadTrade(SqlDataReader reader) =>
        new(reader.GetDateTime("transacted_at"), reader.GetString("ticker"), reader.GetString("type"),
            reader.GetDecimal("quantity"), reader.GetDecimal("unit_price"));

    private static decimal? DecimalOrNull(SqlDataReader reader, string name)
    {
        var ordinal = reader.GetOrdinal(name);
        return reader.IsDBNull(ordinal) ? null : reader.GetDecimal(ordinal);
    }

    private static SqlCommand Procedure(SqlConnection connection, string name, int investorId)
    {
        var command = new SqlCommand(name, connection) { CommandType = CommandType.StoredProcedure };
        command.Parameters.Add("@InvestorId", SqlDbType.Int).Value = investorId;
        return command;
    }
}
