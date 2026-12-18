using Microsoft.Data.SqlClient;

namespace Mizan.Data;

public sealed class AlertArchiveService(InvestorAlertStore store, ILogger<AlertArchiveService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromHours(1));
        do
        {
            try
            {
                await store.ArchiveDueAsync(stoppingToken);
            }
            catch (SqlException exception)
            {
                logger.LogWarning("Alert archiving will retry (SQL error {Number}).", exception.Number);
            }
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
