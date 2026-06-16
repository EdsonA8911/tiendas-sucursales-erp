# Setup Microservices Databases
# Uses PostgreSQL inside Docker container. No local psql required.

$ErrorActionPreference = "Stop"

$PgUser = "admin"
$PgPassword = "erp_secure_password_2024"
$DbScriptsPath = Join-Path (Get-Location).Path "database\service-databases"

function Invoke-PsqlFile {
    param(
        [string]$Database,
        [string]$FilePath
    )

    if (-not (Test-Path $FilePath)) {
        Write-Host "Skipping missing file: $FilePath" -ForegroundColor Yellow
        return
    }

    Write-Host "Executing $FilePath on $Database..."
    Get-Content -Raw $FilePath | docker compose exec -T postgres psql -v ON_ERROR_STOP=1 -U $PgUser -d $Database
}

Write-Host "Starting PostgreSQL and RabbitMQ with Docker Compose..."
docker compose up -d postgres rabbitmq

Write-Host "Waiting for PostgreSQL to be ready..."
Start-Sleep -Seconds 8

Write-Host "Creating independent service databases..."
$CreateDbScript = Join-Path $DbScriptsPath "00-create-databases.sql"
Invoke-PsqlFile -Database "postgres" -FilePath $CreateDbScript

$Databases = @(
    "company",
    "auth",
    "product",
    "inventory",
    "sales",
    "customer",
    "notification"
)

foreach ($db in $Databases) {
    $dbName = "${db}_db"
    $dbDir = Join-Path $DbScriptsPath "${db}-db"

    Write-Host ""
    Write-Host "Initializing $dbName..." -ForegroundColor Cyan

    $SchemaFile = Join-Path $dbDir "01-schema.sql"
    Invoke-PsqlFile -Database $dbName -FilePath $SchemaFile

    if ($db -eq "inventory") {
        $FunctionsFile = Join-Path $dbDir "03-functions.sql"
        Invoke-PsqlFile -Database $dbName -FilePath $FunctionsFile

        $ViewsFile = Join-Path $dbDir "04-views.sql"
        Invoke-PsqlFile -Database $dbName -FilePath $ViewsFile
    }

    $SeedFile = Join-Path $dbDir "02-seed.sql"
    Invoke-PsqlFile -Database $dbName -FilePath $SeedFile
}

Write-Host ""
Write-Host "Setup completed successfully." -ForegroundColor Green
Write-Host ""
Write-Host "Connection strings:"
foreach ($db in $Databases) {
    $upperName = $db.ToUpper()
    Write-Host "${upperName}_DATABASE_URL=postgresql://${PgUser}:${PgPassword}@localhost:5432/${db}_db"
}
Write-Host "RABBITMQ_URL=amqp://guest:guest@localhost:5672/"
