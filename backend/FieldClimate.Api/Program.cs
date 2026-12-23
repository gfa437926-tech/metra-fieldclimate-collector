using Npgsql;

var builder = WebApplication.CreateBuilder(args);
var configuredConnection = builder.Configuration.GetConnectionString("FieldClimate");
var connectionString = !string.IsNullOrWhiteSpace(configuredConnection)
    ? configuredConnection
    : Environment.GetEnvironmentVariable("FIELDCLIMATE_POSTGRES");

if (string.IsNullOrWhiteSpace(connectionString))
    throw new InvalidOperationException(
        "Configure ConnectionStrings:FieldClimate or FIELDCLIMATE_POSTGRES.");

var dataSourceBuilder = new NpgsqlDataSourceBuilder(connectionString);
await using var dataSource = dataSourceBuilder.Build();

builder.WebHost.UseUrls(builder.Configuration["Urls"] ?? "http://127.0.0.1:5187");

var app = builder.Build();

app.MapGet("/api/v1/health", async (CancellationToken cancellationToken) =>
{
    await using var command = dataSource.CreateCommand(
        "select current_database(), now() at time zone 'utc'");
    await using var reader = await command.ExecuteReaderAsync(cancellationToken);
    if (!await reader.ReadAsync(cancellationToken))
        return Results.Problem("Database health query returned no row.");

    return Results.Ok(new
    {
        status = "healthy",
        database = reader.GetString(0),
        databaseUtc = reader.GetDateTime(1)
    });
});

app.MapGet("/api/v1/stations", async (CancellationToken cancellationToken) =>
{
    const string sql = """
        select station_id, station_name, latitude, longitude, altitude_m,
               first_seen_at, last_synced_at
        from fieldclimate.stations
        order by coalesce(station_name, station_id);
        """;

    var items = new List<object>();
    await using var command = dataSource.CreateCommand(sql);
    await using var reader = await command.ExecuteReaderAsync(cancellationToken);
    while (await reader.ReadAsync(cancellationToken))
    {
        items.Add(new
        {
            stationId = reader.GetString(0),
            stationName = reader.IsDBNull(1) ? null : reader.GetString(1),
            latitude = reader.IsDBNull(2) ? (double?)null : reader.GetDouble(2),
            longitude = reader.IsDBNull(3) ? (double?)null : reader.GetDouble(3),
            altitudeM = reader.IsDBNull(4) ? (double?)null : reader.GetDouble(4),
            firstSeenAt = reader.GetFieldValue<DateTimeOffset>(5),
            lastSyncedAt = reader.IsDBNull(6)
                ? (DateTimeOffset?)null
                : reader.GetFieldValue<DateTimeOffset>(6)
        });
    }

    return Results.Ok(new { items });
});

app.MapGet("/api/v1/stations/{stationId}/readings",
    async (string stationId, string? group, int? limit, CancellationToken cancellationToken) =>
{
    if (group is not null && group is not ("hourly" or "daily"))
        return Results.BadRequest(new { error = "group must be hourly or daily" });

    var take = Math.Clamp(limit ?? 100, 1, 1000);
    const string sql = """
        select recorded_at, group_name, measurements, fetched_at
        from fieldclimate.readings
        where station_id = @station_id
          and (@group_name is null or group_name = @group_name)
        order by recorded_at desc
        limit @take;
        """;

    var items = new List<object>();
    await using var command = dataSource.CreateCommand(sql);
    command.Parameters.AddWithValue("station_id", stationId);
    command.Parameters.AddWithValue("group_name", (object?)group ?? DBNull.Value);
    command.Parameters.AddWithValue("take", take);
    await using var reader = await command.ExecuteReaderAsync(cancellationToken);
    while (await reader.ReadAsync(cancellationToken))
    {
        using var measurements = reader.GetFieldValue<System.Text.Json.JsonDocument>(2);
        items.Add(new
        {
            recordedAt = reader.GetFieldValue<DateTimeOffset>(0),
            group = reader.GetString(1),
            measurements = measurements.RootElement.Clone(),
            fetchedAt = reader.GetFieldValue<DateTimeOffset>(3)
        });
    }

    return Results.Ok(new { items });
});

app.Run();
