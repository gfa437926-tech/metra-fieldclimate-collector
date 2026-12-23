using Npgsql;
using NpgsqlTypes;

var builder = WebApplication.CreateBuilder(args);
var configuredConnection = builder.Configuration.GetConnectionString("FieldClimate");
var connectionString = !string.IsNullOrWhiteSpace(configuredConnection)
    ? configuredConnection
    : Environment.GetEnvironmentVariable("FIELDCLIMATE_POSTGRES");

if (string.IsNullOrWhiteSpace(connectionString))
{
    throw new InvalidOperationException(
        "Configure ConnectionStrings:FieldClimate or FIELDCLIMATE_POSTGRES.");
}

var dataSourceBuilder = new NpgsqlDataSourceBuilder(connectionString);
await using var dataSource = dataSourceBuilder.Build();

var allowedOrigins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()
    ?? Array.Empty<string>();
builder.Services.AddCors(options =>
{
    options.AddPolicy("LocalFlutter", policy =>
    {
        if (allowedOrigins.Length > 0)
        {
            policy.WithOrigins(allowedOrigins).AllowAnyHeader().AllowAnyMethod();
        }
    });
});

builder.WebHost.UseUrls(builder.Configuration["Urls"] ?? "http://127.0.0.1:5187");
var app = builder.Build();
app.UseCors("LocalFlutter");

var webRoot = Path.Combine(AppContext.BaseDirectory, "wwwroot");
if (Directory.Exists(webRoot))
{
    app.UseDefaultFiles();
    app.UseStaticFiles();
}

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

app.MapGet("/api/v1/stations", async (
    string? search,
    int? limit,
    int? offset,
    CancellationToken cancellationToken) =>
{
    var take = Math.Clamp(limit ?? 500, 1, 1000);
    var skip = Math.Max(offset ?? 0, 0);
    var pattern = string.IsNullOrWhiteSpace(search) ? null : "%" + search.Trim() + "%";

    const string sql = """
        select station_id, station_name, latitude, longitude, altitude_m,
               first_seen_at, last_synced_at
        from fieldclimate.stations
        where (@pattern::text is null
               or station_id ilike @pattern
               or coalesce(station_name, '') ilike @pattern)
        order by coalesce(station_name, station_id)
        limit @take offset @skip;
        """;

    var items = new List<object>();
    await using var command = dataSource.CreateCommand(sql);
    command.Parameters.AddWithValue("pattern", NpgsqlDbType.Text, (object?)pattern ?? DBNull.Value);
    command.Parameters.AddWithValue("take", take);
    command.Parameters.AddWithValue("skip", skip);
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

    return Results.Ok(new { items, limit = take, offset = skip });
});

app.MapGet("/api/v1/stations/{stationId}/readings", async (
    string stationId,
    string? group,
    int? limit,
    DateTimeOffset? from,
    DateTimeOffset? to,
    CancellationToken cancellationToken) =>
{
    if (string.IsNullOrWhiteSpace(stationId))
        return Results.BadRequest(new { error = "stationId is required" });

    if (group is not null && group is not ("hourly" or "daily"))
        return Results.BadRequest(new { error = "group must be hourly or daily" });

    if (from.HasValue && to.HasValue && from > to)
        return Results.BadRequest(new { error = "from must be earlier than or equal to to" });

    var take = Math.Clamp(limit ?? 100, 1, 1000);
    const string sql = """
        select recorded_at, group_name, measurements, fetched_at
        from fieldclimate.readings
        where station_id = @station_id
          and (@group_name::text is null or group_name = @group_name)
          and (@from_time::timestamptz is null or recorded_at >= @from_time)
          and (@to_time::timestamptz is null or recorded_at <= @to_time)
        order by recorded_at desc
        limit @take;
        """;

    var items = new List<object>();
    await using var command = dataSource.CreateCommand(sql);
    command.Parameters.AddWithValue("station_id", stationId);
    command.Parameters.AddWithValue("group_name", NpgsqlDbType.Text, (object?)group ?? DBNull.Value);
    command.Parameters.AddWithValue("from_time", NpgsqlDbType.TimestampTz, (object?)from ?? DBNull.Value);
    command.Parameters.AddWithValue("to_time", NpgsqlDbType.TimestampTz, (object?)to ?? DBNull.Value);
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

app.MapPost("/api/v1/sync", async (CancellationToken cancellationToken) =>
{
    const string sql = """
        insert into fieldclimate.sync_requests(requested_by)
        values ('local-client');
        """;

    try
    {
        await using var command = dataSource.CreateCommand(sql);
        await command.ExecuteNonQueryAsync(cancellationToken);
        return Results.Accepted(
            "/api/v1/sync/runs",
            new
            {
                status = "queued",
                message = "تم وضع طلب المزامنة في قائمة التنفيذ."
            });
    }
    catch (PostgresException exception) when (exception.SqlState == "23505")
    {
        return Results.Conflict(new
        {
            status = "already_queued",
            message = "هناك طلب مزامنة قيد الانتظار أو التنفيذ بالفعل."
        });
    }
});

app.MapGet("/api/v1/sync/requests", async (
    int? limit,
    CancellationToken cancellationToken) =>
{
    var take = Math.Clamp(limit ?? 10, 1, 50);
    const string sql = """
        select id, requested_at, status, started_at, finished_at, sync_run_id
        from fieldclimate.sync_requests
        order by requested_at desc
        limit @take;
        """;

    var items = new List<object>();
    await using var command = dataSource.CreateCommand(sql);
    command.Parameters.AddWithValue("take", take);
    await using var reader = await command.ExecuteReaderAsync(cancellationToken);

    while (await reader.ReadAsync(cancellationToken))
    {
        items.Add(new
        {
            id = reader.GetGuid(0),
            requestedAt = reader.GetFieldValue<DateTimeOffset>(1),
            status = reader.GetString(2),
            startedAt = reader.IsDBNull(3)
                ? (DateTimeOffset?)null
                : reader.GetFieldValue<DateTimeOffset>(3),
            finishedAt = reader.IsDBNull(4)
                ? (DateTimeOffset?)null
                : reader.GetFieldValue<DateTimeOffset>(4),
            syncRunId = reader.IsDBNull(5) ? (Guid?)null : reader.GetGuid(5)
        });
    }

    return Results.Ok(new { items });
});

app.MapGet("/api/v1/sync/runs", async (
    int? limit,
    CancellationToken cancellationToken) =>
{
    var take = Math.Clamp(limit ?? 20, 1, 100);
    const string sql = """
        select id, started_at, finished_at, status, stations_seen,
               readings_upserted
        from fieldclimate.sync_runs
        order by started_at desc
        limit @take;
        """;

    var items = new List<object>();
    await using var command = dataSource.CreateCommand(sql);
    command.Parameters.AddWithValue("take", take);
    await using var reader = await command.ExecuteReaderAsync(cancellationToken);

    while (await reader.ReadAsync(cancellationToken))
    {
        items.Add(new
        {
            id = reader.GetGuid(0),
            startedAt = reader.GetFieldValue<DateTimeOffset>(1),
            finishedAt = reader.IsDBNull(2)
                ? (DateTimeOffset?)null
                : reader.GetFieldValue<DateTimeOffset>(2),
            status = reader.GetString(3),
            stationsSeen = reader.GetInt32(4),
            readingsUpserted = reader.GetInt32(5),
        });
    }

    return Results.Ok(new { items });
});

if (Directory.Exists(webRoot))
{
    app.MapFallback(async context =>
    {
        if (context.Request.Path.StartsWithSegments("/api"))
        {
            context.Response.StatusCode = StatusCodes.Status404NotFound;
            return;
        }

        context.Response.ContentType = "text/html; charset=utf-8";
        await context.Response.SendFileAsync(Path.Combine(webRoot, "index.html"));
    });
}

app.Run();
