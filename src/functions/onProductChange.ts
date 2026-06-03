// Copyright (c) .NET Foundation. All rights reserved.
// Licensed under the MIT License.

import { app, InvocationContext } from '@azure/functions';

/**
 * Cosmos DB for MongoDB CHANGE-STREAM trigger.
 *
 * Fires once per change stream document inserted/updated in the
 * `products` collection. A separate `leases` collection coordinates
 * change-stream resume tokens across instances.
 *
 * Note: the cosmosDBMongo trigger delivers a single document per
 * invocation (the change-stream `fullDocument` projection), not a batch.
 */
export async function onProductChange(
    document: unknown,
    context: InvocationContext
): Promise<void> {
    if (!document) {
        context.log('Trigger fired with no document.');
        return;
    }

    context.log('Detected change in productsdb.products');
    context.log('Changed document:', JSON.stringify(document));

    // Real-world ideas:
    //   - publish to Event Grid / Service Bus
    //   - update a search index
    //   - send a customer notification
}

app.cosmosDBMongo('onProductChange', {
    connectionStringSetting: 'CosmosDBMongoConnection',
    databaseName: 'productsdb',
    collectionName: 'products',
    leaseDatabaseName: 'productsdb',
    leaseCollectionName: 'leases',
    createIfNotExists: true,
    handler: onProductChange,
});
