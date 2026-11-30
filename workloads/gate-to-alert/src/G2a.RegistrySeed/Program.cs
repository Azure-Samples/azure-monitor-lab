using G2a.Shared;
using Npgsql;

const string DatabaseName = "fleetregistry";
var identityNames = new[]
{
    "id-g2a-bootstrap",
    "id-g2a-gatesim",
    "id-g2a-engine",
    "id-g2a-notifier",
    "id-g2a-portal"
};
await using var dataSource = Database.CreateDataSource(
    "registry-seed", Environment.GetEnvironmentVariable("POSTGRES_USER") ?? "id-g2a-bootstrap");
await EnsureDatabaseAndPrincipalsAsync(dataSource, identityNames);
await EnsureSchemaAndSeedAsync(
    Database.CreateDataSource(
        "registry-seed", Environment.GetEnvironmentVariable("POSTGRES_USER") ?? "id-g2a-bootstrap",
        DatabaseName),
    identityNames);
Console.WriteLine("Registry seed completed: 24 depots, 120 gates, 6,000 vehicles, 36,000 tyres.");

static async Task EnsureDatabaseAndPrincipalsAsync(NpgsqlDataSource dataSource, IEnumerable<string> identities)
{
    await using var connection = await dataSource.OpenConnectionAsync();
    foreach (var identity in identities)
    {
        await using var exists = new NpgsqlCommand("select exists(select 1 from pg_roles where rolname = @name)", connection);
        exists.Parameters.AddWithValue("name", identity);
        if (await exists.ExecuteScalarAsync() is true)
            continue;

        await using var create = new NpgsqlCommand(
            "select * from pgaadauth_create_principal(@name, false, false)", connection);
        create.Parameters.AddWithValue("name", identity);
        await create.ExecuteNonQueryAsync();
    }

    await using var databaseExists = new NpgsqlCommand(
        "select exists(select 1 from pg_database where datname = @name)", connection);
    databaseExists.Parameters.AddWithValue("name", DatabaseName);
    if (await databaseExists.ExecuteScalarAsync() is not true)
    {
        await using var createDatabase = new NpgsqlCommand($"create database \"{DatabaseName}\"", connection);
        await createDatabase.ExecuteNonQueryAsync();
    }

    await using var grantConnect = new NpgsqlCommand(
        """
        grant connect on database fleetregistry to
            "id-g2a-gatesim", "id-g2a-engine", "id-g2a-notifier", "id-g2a-portal"
        """, connection);
    await grantConnect.ExecuteNonQueryAsync();
}

static async Task EnsureSchemaAndSeedAsync(NpgsqlDataSource dataSource, IReadOnlyCollection<string> identities)
{
    await using (dataSource)
    {
    await using var connection = await dataSource.OpenConnectionAsync();
    await using (var schema = new NpgsqlCommand(
        """
        create table if not exists depots (
            id text primary key,
            name text not null,
            region text not null,
            tz text not null
        );
        create table if not exists gates (
            id text primary key,
            depot_id text not null references depots(id),
            firmware text not null
        );
        create table if not exists vehicles (
            id text primary key,
            depot_id text not null references depots(id),
            kind text not null
        );
        create table if not exists tyres (
            vehicle_id text not null references vehicles(id),
            position text not null,
            sensor_id text not null,
            min_pressure_kpa integer not null,
            primary key (vehicle_id, position)
        );
        create table if not exists alerts (
            id uuid primary key,
            vehicle_id text not null references vehicles(id),
            tyre_position text not null,
            type text not null,
            read_at timestamptz not null,
            raised_at timestamptz not null,
            delivered_at timestamptz,
            gate_to_alert_ms double precision,
            late boolean,
            depot_id text not null references depots(id),
            firmware text not null,
            engine_path text not null,
            app_version text not null
        );
        create index if not exists alerts_raised_at_idx on alerts (raised_at desc);
        create index if not exists alerts_depot_read_at_idx on alerts (depot_id, read_at desc);
        """, connection))
        await schema.ExecuteNonQueryAsync();

    await using (var grants = new NpgsqlCommand(
        """
        grant usage on schema public to "id-g2a-gatesim", "id-g2a-engine", "id-g2a-notifier", "id-g2a-portal";
        grant select on depots, gates, vehicles, tyres to "id-g2a-gatesim";
        grant select, insert, update on vehicles, tyres, alerts to "id-g2a-engine";
        grant select on depots to "id-g2a-portal";
        grant select on alerts to "id-g2a-portal";
        grant select (id) on alerts to "id-g2a-notifier";
        grant update (delivered_at, gate_to_alert_ms, late) on alerts to "id-g2a-notifier";
        """, connection))
        await grants.ExecuteNonQueryAsync();

    await using var seed = new NpgsqlCommand(
        """
        insert into depots (id, name, region, tz)
        select prefix || '-' || lpad(depot_no::text, 2, '0'),
               prefix || '-' || lpad(depot_no::text, 2, '0'),
               region, 'America/Chicago'
        from (values ('DAL', 'North Texas'), ('HOU', 'Gulf Coast'), ('SAT', 'Central Texas'))
             as regions(prefix, region)
        cross join generate_series(1, 8) as depot_no
        on conflict (id) do update set name = excluded.name, region = excluded.region, tz = excluded.tz;

        insert into gates (id, depot_id, firmware)
        select d.id || '-GATE-' || lpad(gate_no::text, 2, '0'), d.id, '3.7'
        from depots d cross join generate_series(1, 5) as gate_no
        on conflict (id) do update set depot_id = excluded.depot_id;

        with numbered as (
            select d.id as depot_id, row_number() over (order by d.id, vehicle_no)::integer as vehicle_number,
                   vehicle_no
            from depots d cross join generate_series(0, 249) as vehicle_no
        )
        insert into vehicles (id, depot_id, kind)
        select 'V-' || lpad(vehicle_number::text, 6, '0'), depot_id,
               case when vehicle_no % 2 = 0 then 'truck' else 'trailer' end
        from numbered
        on conflict (id) do update set depot_id = excluded.depot_id, kind = excluded.kind;

        insert into tyres (vehicle_id, position, sensor_id, min_pressure_kpa)
        select v.id, position_no::text, 'S-' || v.id || '-' || position_no::text, 780
        from vehicles v cross join generate_series(1, 6) as position_no
        on conflict (vehicle_id, position) do update
        set sensor_id = excluded.sensor_id, min_pressure_kpa = excluded.min_pressure_kpa;
        """, connection);
    await seed.ExecuteNonQueryAsync();

    foreach (var identity in identities)
        if (!new[] { "id-g2a-bootstrap" }.Contains(identity, StringComparer.Ordinal))
            Console.WriteLine($"Database role provisioned: {identity}");
    }
}
