// Copyright (c) .NET Foundation. All rights reserved.
// Licensed under the MIT License.

import { app, HttpRequest, HttpResponseInit, InvocationContext, input } from '@azure/functions';

/**
 * HTTP-triggered function that reads a product by id from Azure Cosmos DB for MongoDB
 * using the cosmosDBMongo INPUT binding.
 *
 * The {id} route segment is bound into the queryString filter via the
 * standard binding-expression syntax.
 *
 * Try it locally:
 *   curl http://localhost:7071/api/products/p-001
 */
const productInput = input.cosmosDBMongo({
    connectionStringSetting: 'CosmosDBMongoConnection',
    databaseName: 'productsdb',
    collectionName: 'products',
    queryString: '{{ "id": "{id}" }}',
});

export async function getProduct(
    request: HttpRequest,
    context: InvocationContext
): Promise<HttpResponseInit> {
    const id = request.params.id;
    const docs = context.extraInputs.get(productInput) as unknown[] | null;

    context.log(`Lookup for product id=${id} returned ${docs?.length ?? 0} document(s).`);

    if (!docs || docs.length === 0) {
        return { status: 404, jsonBody: { error: `Product ${id} not found.` } };
    }

    return { status: 200, jsonBody: docs[0] };
}

app.http('getProduct', {
    methods: ['GET'],
    route: 'products/{id}',
    authLevel: 'function',
    extraInputs: [productInput],
    handler: getProduct,
});

