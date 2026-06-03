#!/usr/bin/env node
/**
 * Ensures the `products` (data) and `leases` (change-stream lease) collections
 * exist on the Cosmos DB for MongoDB vCore cluster.
 *
 * Cosmos DB for MongoDB vCore has no ARM data-plane API for creating
 * collections, AND none of the cosmosDBMongo bindings auto-create the
 * source collection on startup -- the trigger in particular will fail
 * with "Collection not found" when its change-stream listener launches.
 *
 * So we create them via the Mongo wire protocol from the postprovision
 * hook, after `azd provision` has built the connection string.
 *
 * Inputs (env vars):
 *   MONGO_CONNECTION_STRING  full mongodb+srv URI w/ password URL-encoded
 *   COSMOS_DATABASE_NAME     e.g. productsdb
 *   COSMOS_COLLECTION_NAME   e.g. products
 *   COSMOS_LEASE_COLLECTION_NAME  e.g. leases (optional, defaults to "leases")
 */

const { MongoClient } = require('mongodb');

async function ensureCollection(db, name) {
  const existing = await db.listCollections({ name }, { nameOnly: true }).toArray();
  if (existing.length > 0) {
    console.log(`  - ${db.databaseName}.${name} already exists`);
    return;
  }
  await db.createCollection(name);
  console.log(`  - created ${db.databaseName}.${name}`);
}

(async () => {
  const conn = process.env.MONGO_CONNECTION_STRING;
  const dbName = process.env.COSMOS_DATABASE_NAME || 'productsdb';
  const dataColl = process.env.COSMOS_COLLECTION_NAME || 'products';
  const leaseColl = process.env.COSMOS_LEASE_COLLECTION_NAME || 'leases';

  if (!conn) {
    console.error('MONGO_CONNECTION_STRING is not set.');
    process.exit(1);
  }

  const client = new MongoClient(conn, { serverSelectionTimeoutMS: 30000 });
  try {
    console.log(`Connecting to vCore cluster...`);
    await client.connect();
    const db = client.db(dbName);
    console.log(`Ensuring collections exist in '${dbName}':`);
    await ensureCollection(db, dataColl);
    await ensureCollection(db, leaseColl);
    console.log('Done.');
  } finally {
    await client.close();
  }
})().catch((err) => {
  console.error('Failed to ensure collections:', err.message || err);
  process.exit(1);
});
