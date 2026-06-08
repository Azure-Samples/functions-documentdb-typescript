#!/usr/bin/env pwsh
# Postprovision hook:
#   1) writes local.settings.json so `func start` can run the app against the
#      freshly-deployed Azure Cosmos DB for MongoDB vCore cluster.
#   2) ensures the data + lease collections exist (Cosmos DB for MongoDB vCore
#      has no ARM data-plane API for collections, and the cosmosDBMongo trigger
#      will fail with "Collection not found" if its source collection does not
#      already exist when the change-stream listener starts).
#
# Bicep produces a fully-formed connection string (password URL-encoded via
# uriComponent()) and surfaces it as the MONGO_CONNECTION_STRING output, so we
# just read it from the azd environment.

$ErrorActionPreference = "Stop"

Write-Host "Reading azd environment values..." -ForegroundColor Cyan
$envJson = azd env get-values --output json | ConvertFrom-Json

$conn           = $envJson.MONGO_CONNECTION_STRING
$databaseName   = $envJson.COSMOS_DATABASE_NAME
$collectionName = $envJson.COSMOS_COLLECTION_NAME
$leaseName      = $envJson.COSMOS_LEASE_COLLECTION_NAME

if (-not $conn) {
    Write-Error "MONGO_CONNECTION_STRING is missing from the azd environment. Did 'azd provision' succeed?"
    exit 1
}

# --- 1) write local.settings.json ---
$settings = [ordered]@{
    IsEncrypted = $false
    Values = [ordered]@{
        AzureWebJobsStorage      = "UseDevelopmentStorage=true"
        FUNCTIONS_WORKER_RUNTIME = "node"
        CosmosDBMongoConnection  = $conn
        COSMOS_DATABASE_NAME     = $databaseName
        COSMOS_COLLECTION_NAME   = $collectionName
    }
}

$settings | ConvertTo-Json -Depth 4 |
    Set-Content -Encoding utf8 (Join-Path $PSScriptRoot "..\..\local.settings.json")

Write-Host "Wrote local.settings.json." -ForegroundColor Green

# --- 2) ensure collections exist on the vCore cluster ---
$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
Push-Location $repoRoot
try {
    if (-not (Test-Path (Join-Path $repoRoot "node_modules\mongodb"))) {
        Write-Host "Installing npm dependencies (needed for collection bootstrap)..." -ForegroundColor Cyan
        npm install --silent
    }
    Write-Host "Ensuring collections exist on the vCore cluster..." -ForegroundColor Cyan
    $env:MONGO_CONNECTION_STRING      = $conn
    $env:COSMOS_DATABASE_NAME         = $databaseName
    $env:COSMOS_COLLECTION_NAME       = $collectionName
    $env:COSMOS_LEASE_COLLECTION_NAME = $leaseName
    node (Join-Path $PSScriptRoot "ensureCollections.cjs")
    if ($LASTEXITCODE -ne 0) {
        Write-Error "ensureCollections.cjs failed (exit code $LASTEXITCODE)."
        exit $LASTEXITCODE
    }
} finally {
    Pop-Location
}

Write-Host "Postprovision complete. You can now run 'func start' or 'azd deploy'." -ForegroundColor Green
