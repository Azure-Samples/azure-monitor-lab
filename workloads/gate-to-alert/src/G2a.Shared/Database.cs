using Azure.Core;
using Azure.Identity;
using Npgsql;

namespace G2a.Shared;

public static class Database
{
    private static readonly TokenRequestContext TokenContext = new(
        ["https://ossrdbms-aad.database.windows.net/.default"]);

    public static TokenCredential CreateCredential() => new DefaultAzureCredential();

    public static NpgsqlDataSource CreateDataSource(
        string applicationName,
        string? userName = null,
        string? databaseName = null)
    {
        var host = Required("POSTGRES_HOST");
        var connectionString = new NpgsqlConnectionStringBuilder
        {
            Host = host,
            Port = 5432,
            Database = databaseName ?? Environment.GetEnvironmentVariable("POSTGRES_DATABASE") ?? "fleetregistry",
            Username = userName ?? Required("POSTGRES_USER"),
            SslMode = SslMode.VerifyFull,
            MaxPoolSize = int.TryParse(Environment.GetEnvironmentVariable("POSTGRES_MAX_POOL_SIZE"), out var size)
                ? size
                : 50,
            Timeout = 15,
            CommandTimeout = 10,
            ApplicationName = applicationName
        };

        var credential = CreateCredential();
        var builder = new NpgsqlDataSourceBuilder(connectionString.ConnectionString)
        {
            Name = applicationName
        };
        builder.UsePeriodicPasswordProvider(
            async (_, cancellationToken) =>
            {
                var token = await credential.GetTokenAsync(TokenContext, cancellationToken);
                return token.Token;
            },
            TimeSpan.FromMinutes(55),
            TimeSpan.FromSeconds(5));

        return builder.Build();
    }

    public static string Required(string name) =>
        Environment.GetEnvironmentVariable(name) is { Length: > 0 } value
            ? value
            : throw new InvalidOperationException($"Required setting {name} is missing.");
}
