[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet("help", "start", "baseline", "verify", "status")]
    [string]$Action = "help"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectRoot

$BaselinePath = Join-Path $ProjectRoot ".runtime\phase4-idempotency-baseline.txt"
$SnapshotSqlPath = Join-Path $ProjectRoot "sql\verify_phase4_idempotency.sql"
$ExpectedRawFiles = @(
    "olist_customers_dataset.csv",
    "olist_geolocation_dataset.csv",
    "olist_order_items_dataset.csv",
    "olist_order_payments_dataset.csv",
    "olist_order_reviews_dataset.csv",
    "olist_orders_dataset.csv",
    "olist_products_dataset.csv",
    "olist_sellers_dataset.csv",
    "product_category_name_translation.csv"
)

function Assert-DockerReady {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        throw "Docker was not found. Install or open Docker Desktop, then try again."
    }

    & docker info *> $null
    if ($LASTEXITCODE -ne 0) {
        throw "Docker Engine is not ready. Open Docker Desktop and wait for Engine running."
    }
}

function Assert-ProjectInputs {
    if (-not (Test-Path -LiteralPath ".env" -PathType Leaf)) {
        throw "Missing .env. Copy .env.example to .env and set the local values first."
    }

    $missingFiles = @(foreach ($fileName in $ExpectedRawFiles) {
        if (-not (Test-Path -LiteralPath (Join-Path "data\raw" $fileName) -PathType Leaf)) {
            $fileName
        }
    })

    if ($missingFiles.Count -gt 0) {
        throw "Missing Olist CSV files in data\raw: $($missingFiles -join ', ')"
    }
}

function Get-DotEnvValue {
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [string]$DefaultValue
    )

    $prefix = "$Name="
    $matches = @(Get-Content -LiteralPath ".env" | Where-Object {
        $_.TrimStart().StartsWith($prefix, [System.StringComparison]::Ordinal)
    })
    if ($matches.Count -eq 0) {
        return $DefaultValue
    }

    $value = $matches[-1].Trim().Substring($prefix.Length).Trim()
    return $value.Trim('"').Trim("'")
}

function Invoke-DockerStep {
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [Parameter(Mandatory)]
        [string[]]$DockerArguments
    )

    Write-Host ""
    Write-Host "==> $Title" -ForegroundColor Cyan
    & docker @DockerArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Step failed: $Title (docker exit code $LASTEXITCODE)"
    }
}

function Get-IdempotencySnapshot {
    $databaseUser = Get-DotEnvValue -Name "POSTGRES_USER" -DefaultValue "ecommerce_user"
    $databaseName = Get-DotEnvValue -Name "POSTGRES_DB" -DefaultValue "ecommerce_db"
    $sqlText = Get-Content -LiteralPath $SnapshotSqlPath -Raw

    $psqlArguments = @(
        "compose", "exec", "-T", "postgres", "psql",
        "-X", "-v", "ON_ERROR_STOP=1", "-U", $databaseUser,
        "-d", $databaseName, "-At", "-F", "|"
    )
    $output = @($sqlText | & docker @psqlArguments)
    if ($LASTEXITCODE -ne 0) {
        throw "Could not read the Phase 4 idempotency snapshot from PostgreSQL. Run the main Kestra flow successfully once, then create the baseline."
    }

    return ($output -join "`n").Trim()
}

switch ($Action) {
    "start" {
        Assert-DockerReady
        Assert-ProjectInputs
        Invoke-DockerStep "Build the image used by Kestra tasks" @(
            "compose", "--profile", "ingestion", "build", "ingestion"
        )
        Invoke-DockerStep "Start PostgreSQL, pgAdmin, and Kestra" @(
            "compose", "--profile", "orchestration", "up", "-d",
            "postgres", "pgadmin", "kestra-postgres", "kestra"
        )
        Invoke-DockerStep "Show Phase 4 service status" @(
            "compose", "--profile", "orchestration", "ps"
        )

        Write-Host ""
        Write-Host "Phase 4 environment is ready." -ForegroundColor Green
        Write-Host "Kestra:  http://localhost:8080"
        Write-Host "pgAdmin: http://localhost:5050"
        Write-Host "Next: execute the main flow once, run 'baseline', execute it again, then run 'verify'."
    }

    "baseline" {
        Assert-DockerReady
        New-Item -ItemType Directory -Path (Split-Path -Parent $BaselinePath) -Force | Out-Null
        $snapshot = Get-IdempotencySnapshot
        Set-Content -LiteralPath $BaselinePath -Value $snapshot -Encoding UTF8
        Write-Host "Baseline saved:" -ForegroundColor Green
        Write-Host $snapshot
        Write-Host ""
        Write-Host "Now execute university.ecommerce.olist_ecommerce_pipeline in Kestra."
    }

    "verify" {
        Assert-DockerReady
        if (-not (Test-Path -LiteralPath $BaselinePath -PathType Leaf)) {
            throw "No baseline exists. Run '.\scripts\phase4_demo.ps1 baseline' first."
        }

        $before = (Get-Content -LiteralPath $BaselinePath -Raw).Trim()
        $after = Get-IdempotencySnapshot
        Write-Host "Before: $before"
        Write-Host "After:  $after"
        if ($before -ne $after) {
            throw "IDEMPOTENCY FAIL: the stable data snapshot changed after the Kestra rerun."
        }

        Write-Host ""
        Write-Host "IDEMPOTENCY PASS: all stable row counts, revenue, and the fingerprint are unchanged." -ForegroundColor Green
        Write-Host "For failure evidence, manually execute university.ecommerce.olist_ecommerce_failure_demo and open the failed task's Logs tab."
    }

    "status" {
        Assert-DockerReady
        Invoke-DockerStep "Show Phase 4 service status" @(
            "compose", "--profile", "orchestration", "ps"
        )
    }

    default {
        Write-Host "Course Phase 4 - Kestra live-demo helper" -ForegroundColor Cyan
        Write-Host ""
        Write-Host "Run from the repository root:"
        Write-Host "  powershell -ExecutionPolicy Bypass -File .\scripts\phase4_demo.ps1 start"
        Write-Host "  # Execute university.ecommerce.olist_ecommerce_pipeline once (initial load)"
        Write-Host "  powershell -ExecutionPolicy Bypass -File .\scripts\phase4_demo.ps1 baseline"
        Write-Host "  # Execute university.ecommerce.olist_ecommerce_pipeline again (rerun proof)"
        Write-Host "  powershell -ExecutionPolicy Bypass -File .\scripts\phase4_demo.ps1 verify"
        Write-Host "  powershell -ExecutionPolicy Bypass -File .\scripts\phase4_demo.ps1 status"
        Write-Host ""
        Write-Host "Failure-log demo: manually execute university.ecommerce.olist_ecommerce_failure_demo."
        Write-Host "Full instructions: docs\phase4_notes.md"
    }
}
