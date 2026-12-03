import { locationApiOpenApi } from './openApi.ts';

describe('Any-Location OpenAPI contract', () => {
  it('documents Firebase bearer authentication and every read hierarchy route', () => {
    expect(locationApiOpenApi.openapi).toBe('3.1.0');
    expect(locationApiOpenApi.components.securitySchemes.firebaseBearer.scheme).toBe('bearer');
    expect(Object.keys(locationApiOpenApi.paths)).toEqual(expect.arrayContaining([
      '/countries',
      '/countries/{countryCode}/profile',
      '/countries/{countryCode}/schema',
      '/countries/{countryCode}/locations',
      '/locations/{referenceCode}',
      '/countries/{countryCode}/resolve-location',
      '/countries/{countryCode}/resolve-locations',
      '/countries/{countryCode}/export',
      '/dataset-editions',
      '/dataset-editions/{uid}/locations',
      '/webhooks',
      '/webhooks/{uid}',
      '/admin/api-clients',
      '/admin/api-scope-catalog',
      '/admin/api-scope-locations',
      '/admin/api-clients/{uid}/revoke',
      '/locations/{referenceCode}/api',
      '/locations/{referenceCode}/children',
      '/locations/{referenceCode}/subtree',
      '/locations/{referenceCode}/descendants',
      '/locations/{referenceCode}/ancestors',
      '/locations/{referenceCode}/geometry',
      '/locations/{referenceCode}/leader',
      '/locations/{referenceCode}/map',
      '/locations/{referenceCode}/leadership-history',
      '/locations/{referenceCode}/leader/end',
    ]));
  });

  it('requires a country hierarchy level when selecting service-client locations', () => {
    const operation = locationApiOpenApi.paths['/admin/api-scope-locations'].get;
    const level = operation.parameters.find((parameter) => parameter.name === 'level');
    const parent = operation.parameters.find((parameter) => parameter.name === 'parentReferenceCode');

    expect(level).toMatchObject({ in: 'query', required: true, schema: { type: 'integer', minimum: 1 } });
    expect(parent).toMatchObject({ in: 'query', required: false });
  });
});
