#!/usr/bin/env bash
# Postprovision hook:
#   1) writes local.settings.json so `func start` can run the app against the
#      freshly-deployed Azure Cosmos DB for MongoDB vCore cluster.
#   2) ensures the data + lease collections exist (Cosmos DB for MongoDB vCore
#      has no ARM data-plane API for collections, and the cosmosDBMongo trigger
#      will fail with "Collection not found" if its source collection does not
#      already exist when the change-stream listener starts).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "Reading azd environment values..."
ENV_JSON=$(azd env get-values --output json)

CONN=$(echo "$ENV_JSON" | jq -r '.MONGO_CONNECTION_STRING')
DATABASE_NAME=$(echo "$ENV_JSON" | jq -r '.COSMOS_DATABASE_NAME')
COLLECTION_NAME=$(echo "$ENV_JSON" | jq -r '.COSMOS_COLLECTION_NAME')
LEASE_NAME=$(echo "$ENV_JSON" | jq -r '.COSMOS_LEASE_COLLECTION_NAME')

if [[ -z "$CONN" || "$CONN" == "null" ]]; then
  echo "MONGO_CONNECTION_STRING is missing from the azd environment. Did 'azd provision' succeed?" >&2
  exit 1
fi

# --- 1) write local.settings.json ---
cat > "$REPO_ROOT/local.settings.json" <<EOF
{
  "IsEncrypted": false,
  "Values": {
    "AzureWebJobsStorage": "UseDevelopmentStorage=true",
    "FUNCTIONS_WORKER_RUNTIME": "node",
    "CosmosDBMongoConnection": "$CONN",
    "COSMOS_DATABASE_NAME": "$DATABASE_NAME",
    "COSMOS_COLLECTION_NAME": "$COLLECTION_NAME"
  }
}
EOF

echo "Wrote local.settings.json."

# --- 2) ensure collections exist on the vCore cluster ---
cd "$REPO_ROOT"
if [[ ! -d "node_modules/mongodb" ]]; then
  echo "Installing npm dependencies (needed for collection bootstrap)..."
  npm install --silent
fi

echo "Ensuring collections exist on the vCore cluster..."
MONGO_CONNECTION_STRING="$CONN" \
  COSMOS_DATABASE_NAME="$DATABASE_NAME" \
  COSMOS_COLLECTION_NAME="$COLLECTION_NAME" \
  COSMOS_LEASE_COLLECTION_NAME="$LEASE_NAME" \
  node "$SCRIPT_DIR/ensureCollections.cjs"

echo "Postprovision complete. You can now run 'func start' or 'azd deploy'."