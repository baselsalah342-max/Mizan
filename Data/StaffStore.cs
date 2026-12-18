using System.Data;
using Microsoft.Data.SqlClient;

namespace Mizan.Data;

public sealed class StaffRow(IReadOnlyDictionary<string, object?> values)
{
    public string Text(string name) => values[name] as string ?? "";
    public int Id(string name) => (int)values[name]!;
    public decimal? Number(string name) => (decimal?)values[name];
    public DateTime? Date(string name) => (DateTime?)values[name];
    public bool Flag(string name) => (bool)values[name]!;
}

public sealed class StaffStore(IConfiguration configuration)
{
    private readonly string? connectionString = configuration.GetConnectionString("Mizan");

    public async Task<IReadOnlyList<StaffRow>[]> ReadAsync(int actor, string procedure, CancellationToken token,
        params SqlParameter[] parameters)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Command(connection, actor, procedure, parameters);
        await connection.OpenAsync(token);
        await using var reader = await command.ExecuteReaderAsync(token);
        var results = new List<IReadOnlyList<StaffRow>>();
        do
        {
            var rows = new List<StaffRow>();
            var columns = Enumerable.Range(0, reader.FieldCount).Select(reader.GetName).ToArray();
            while (await reader.ReadAsync(token))
            {
                var values = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
                for (var column = 0; column < columns.Length; column++)
                    values.Add(columns[column], reader.IsDBNull(column) ? null : reader.GetValue(column));
                rows.Add(new(values));
            }
            results.Add(rows);
        } while (await reader.NextResultAsync(token));
        return results.ToArray();
    }

    public async Task WriteAsync(int actor, string procedure, CancellationToken token, params SqlParameter[] parameters)
    {
        await using var connection = new SqlConnection(connectionString);
        await using var command = Command(connection, actor, procedure, parameters);
        await connection.OpenAsync(token);
        await command.ExecuteNonQueryAsync(token);
    }

    private static SqlCommand Command(SqlConnection connection, int actor, string procedure, SqlParameter[] parameters)
    {
        var command = new SqlCommand("dbo." + procedure, connection) { CommandType = CommandType.StoredProcedure };
        command.Parameters.Add("@ActorId", SqlDbType.Int).Value = actor;
        command.Parameters.AddRange(parameters);
        return command;
    }

    public static SqlParameter Id(string name, int? value) => Parameter(name, SqlDbType.Int, value);
    public static SqlParameter Text(string name, string? value, int length) =>
        new(name, SqlDbType.NVarChar, length) { Value = (object?)value ?? DBNull.Value };
    public static SqlParameter Number(string name, decimal? value) =>
        new(name, SqlDbType.Decimal) { Value = (object?)value ?? DBNull.Value, Precision = 19, Scale = 4 };
    public static SqlParameter Date(string name, DateTime? value) => Parameter(name, SqlDbType.Date, value);
    public static SqlParameter Timestamp(string name, DateTime? value) => Parameter(name, SqlDbType.DateTime2, value);
    public static SqlParameter Flag(string name, bool value) => Parameter(name, SqlDbType.Bit, value);
    public static SqlParameter Output(string name) => new(name, SqlDbType.Int) { Direction = ParameterDirection.Output };

    private static SqlParameter Parameter(string name, SqlDbType type, object? value) =>
        new(name, type) { Value = value ?? DBNull.Value };
}
