# Azure Functions + Azure Cosmos DB for MongoDB vCore (TypeScript) – Sample

An Azure Functions sample that uses the
**`cosmosDBMongo` trigger and input bindings**. It builds a tiny **Product Catalog** API on top of the vCore cluster,
demonstrates the trigger and input bindings, and deploys to **Azure Functions
Flex Consumption** with one command.

## What you get

| Function | Trigger | cosmosDBMongo binding | Purpose |
| --- | --- | --- | --- |
| `getProduct`      | HTTP `GET /api/products/{id}`              | **input**   | Look a product up by id |
| `onProductChange` | **`cosmosDBMongo` trigger (change stream)** | –          | React to inserts / updates in real time |

> Documents are seeded with the `mongosh` snippet below

## Top use cases

- **Real-time catalog / inventory updates** — fan changes out to search, cache, or notification systems via the vCore change-stream trigger.
- **Lightweight read APIs** — author HTTP GET endpoints in TypeScript with zero MongoDB driver code via the input binding.
- **Event-driven enrichment** — run AI / ML enrichment on new documents the moment they land.
- **Mongo customers moving to Azure** — keep your existing MongoDB workloads on a managed vCore cluster while modernising the compute tier to serverless Functions.

## Architecture

```
HTTP client ──► Function App (Flex Consumption, Node 22)
                  │
                  ├── getProduct      ◄── [input]   ◄── Cosmos DB for MongoDB vCore
                  └── onProductChange ◄── [trigger – change stream] ◄ Cosmos DB for MongoDB vCore

         mongosh / any Mongo client ──► (writes seed data) ──► Cosmos DB for MongoDB vCore
```

## Prerequisites

- [Node.js 20+](https://nodejs.org/)
- [Azure Functions Core Tools v4](https://learn.microsoft.com/azure/azure-functions/functions-run-local)
- [Azure Developer CLI (`azd`) 1.10+](https://learn.microsoft.com/azure/developer/azure-developer-cli/install-azd)
- [Azure CLI (`az`)](https://learn.microsoft.com/cli/azure/install-azure-cli)
- [`mongosh`](https://www.mongodb.com/docs/mongodb-shell/install/) (or any MongoDB client) for seeding data
- An Azure subscription

## Quickstart – `azd up`

```bash
# 1. Clone
git clone https://github.com/Azure-Samples/functions-documentdb-typescript
cd functions-documentdb-typescript

# 2. Sign in
azd auth login
az login

# 3. Set the Cosmos DB for MongoDB vCore admin password.
#    This is a SECURE parameter (it never lands in main.parameters.json).
#    If you skip this step, `azd up` will prompt for it interactively.
azd env set MONGO_ADMIN_PASSWORD '<a-strong-password>'

# 4. Provision + deploy in one shot.
azd up
```

`azd up` will:

1. Provision a resource group, **Cosmos DB for MongoDB vCore** cluster (Free tier),
   storage account, App Insights, and a Flex Consumption Function App.
2. Embed the cluster connection string (with admin user + password substituted)
   into the Function App as an app setting named **`CosmosDBMongoConnection`**.
3. Build the TypeScript app and deploy it.
4. Run the **postprovision** hook, which:
   - Writes a local `local.settings.json` so you can immediately run the app on your machine.
   - Creates the `products` and `leases` collections on the vCore cluster (see [Collections must exist before func start](#collections-must-exist-before-func-start) below).

## Configure the connection string

There are two ways the Function App finds the **`CosmosDBMongoConnection`**
setting that the bindings read from:

### A. Deploy with `azd up` (recommended)

`azd up` provisions the vCore cluster and **automatically wires the
connection string into the Function App's app settings** in Azure
(see [`infra/main.bicep`](infra/main.bicep)). The postprovision hook then
writes a fully-populated `local.settings.json` to the repo root so the
app also runs locally.

### B. Bring your own vCore cluster (manual / local-only)

If you already have a Cosmos DB for MongoDB vCore cluster, skip `azd up`
and create `local.settings.json` from the template instead:

```bash
cp local.settings.json.sample local.settings.json
```

Then edit `local.settings.json` and set `CosmosDBMongoConnection` to your
cluster's connection string. **The password must be URL-encoded** in the
connection string. You can get the raw template from the portal or via
the CLI:

```bash
SUB=$(az account show --query id -o tsv)
az rest --method post \
  --url "https://management.azure.com/subscriptions/$SUB/resourceGroups/<your-rg>/providers/Microsoft.DocumentDB/mongoClusters/<your-cluster>/listConnectionStrings?api-version=2024-07-01" \
  --query "connectionStrings[0].connectionString" -o tsv
```

Replace `<user>` and `<password>` placeholders before pasting it in.

When deploying to your own Function App (without `azd`), set the same
value as an app setting named `CosmosDBMongoConnection`.


## Collections must exist before `func start`

Cosmos DB for MongoDB **vCore** has no ARM data-plane API for creating
collections, and **the `cosmosDBMongo` trigger does not auto-create the
source collection** when the host starts:

| Binding | Behavior on a missing collection |
| --- | --- |
| `trigger` | The change-stream listener fails to start with `Collection not found`. |
| `input`   | A query against a missing collection just returns no documents (no auto-create). |

So the trigger requires the data collection (`products`) **and** its
lease collection (`leases`) to already exist when the Functions host
launches its listeners.

The `azd up` postprovision hook handles this for you by running
[`infra/scripts/ensureCollections.cjs`](infra/scripts/ensureCollections.cjs),
which uses the Node MongoDB driver to `createCollection` (idempotent — a
no-op if they already exist).

If you bring your own cluster, create them yourself before `func start`:

```bash
# Using mongosh
mongosh "<your-connection-string>" --eval "db.getSiblingDB('productsdb').createCollection('products'); db.getSiblingDB('productsdb').createCollection('leases');"

# Or run the bundled Node script
MONGO_CONNECTION_STRING="<your-connection-string>" \
  COSMOS_DATABASE_NAME=productsdb \
  COSMOS_COLLECTION_NAME=products \
  COSMOS_LEASE_COLLECTION_NAME=leases \
  node infra/scripts/ensureCollections.cjs
```

## Run locally

```bash
npm install
npm run build
func start
```

### Seed a document and try the API

The sample does not expose a write endpoint; insert documents directly
with `mongosh` (or any MongoDB driver). The `onProductChange` trigger
fires immediately on the insert, and `getProduct` reads the document
back through the **input** binding.

```bash
# 1. Seed via mongosh (replace with your CosmosDBMongoConnection value)
mongosh "<your-connection-string>" --eval '
  db.getSiblingDB("productsdb").products.insertOne({
    id: "p-001", name: "Surface Laptop", price: 1299
  })
'

# 2. Watch the func start console — you will see:
#    Executing Functions.onProductChange ...
#    Detected change in productsdb.products
#    Changed document: { ... fullDocument: { id: "p-001", ... } }

# 3. Read it back through the cosmosDBMongo input binding
curl http://localhost:7071/api/products/p-001
```

## Project layout

```
.
├── azure.yaml                 # azd service definition
├── host.json                  # Functions host config (Preview extension bundle)
├── package.json               # @azure/functions 4.16.0-preview
├── tsconfig.json
├── src/
│   ├── index.ts
│   └── functions/
│       ├── getProduct.ts      # HTTP + cosmosDBMongo INPUT binding
│       └── onProductChange.ts # cosmosDBMongo TRIGGER (vCore change stream)
├── infra/
│   ├── main.bicep             # subscription-scope deployment
│   ├── main.parameters.json
│   ├── abbreviations.json
│   ├── app/
│   │   ├── api.bicep          # Function App (Flex Consumption)
│   │   ├── db.bicep           # Cosmos DB for MongoDB vCore cluster + firewall
│   │   └── rbac.bicep         # MI role assignments (storage + AppInsights)
│   └── scripts/
│       ├── ensureCollections.cjs   # idempotent collection bootstrap
│       ├── setuplocalenvironment.ps1
│       └── setuplocalenvironment.sh
└── .vscode/                   # VS Code launch / tasks / extensions
```

## How the bindings are wired

```ts
// INPUT (route segment {id} flows into the Mongo query filter)
const productInput = input.cosmosDBMongo({
    connectionStringSetting: 'CosmosDBMongoConnection',
    databaseName: 'productsdb',
    collectionName: 'products',
    queryString: '{{ "id": "{id}" }}',
});

// TRIGGER (change stream + lease collection)
app.cosmosDBMongo('onProductChange', {
    connectionStringSetting: 'CosmosDBMongoConnection',
    databaseName: 'productsdb',
    collectionName: 'products',
    leaseDatabaseName: 'productsdb',
    leaseCollectionName: 'leases',
    createIfNotExists: true,
    handler: onProductChange,
});
```

> The literal JSON braces in `queryString` are doubled (`{{ ... }}`) to
> escape them from the Functions binding-expression template parser; the
> single-brace `{id}` segment is replaced with the route value at runtime.

## Clean up

```bash
azd down --purge
```

## Resources

| Repository | Purpose |
| --- | --- |
| [Azure/azure-functions-nodejs-library](https://github.com/Azure/azure-functions-nodejs-library) | Node.js programming model — provides the `cosmosDBMongo` trigger / input / output binding APIs (`app.cosmosDBMongo`, `input.cosmosDBMongo`, `output.cosmosDBMongo`) used in this sample. |
| [Azure/Azure-functions-mongodb-extension](https://github.com/Azure/Azure-functions-mongodb-extension) | .NET extension that implements the `cosmosDBMongo` bindings on the host side. Shipped via the Azure Functions Extension Bundle. |
