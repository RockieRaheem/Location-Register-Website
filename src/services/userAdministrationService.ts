import { auth } from '../config/firebase';
import type { ApplicationRole } from './firebaseAuthService';

export interface RegisteredUserAccess {
  uid: string;
  email: string;
  name: string;
  emailVerified: boolean;
  disabled: boolean;
  role: ApplicationRole;
  assignedCountryCodes: string[];
  assignedLocationReferenceCodes: string[];
  createdAt: string;
  lastSignInAt: string | null;
}

export async function authenticatedApiRequest<T>(url: string, init?: RequestInit): Promise<T> {
  const token = await auth.currentUser?.getIdToken();
  if (!token) throw new Error('Sign in as the system owner first.');
  const headers = new Headers(init?.headers);
  headers.set('Authorization', `Bearer ${token}`);
  if (init?.body) headers.set('Content-Type', 'application/json');
  headers.set('Accept', 'application/json');
  const response = await fetch(url, { ...init, headers });
  const contentType = response.headers.get('content-type') || '';
  const rawBody = response.status === 204 ? '' : await response.text();
  let body: any = null;
  if (rawBody && contentType.includes('application/json')) {
    try {
      body = JSON.parse(rawBody);
    } catch {
      throw new Error(`The API returned malformed JSON (${response.status} ${response.statusText}).`);
    }
  } else if (rawBody) {
    const summary = rawBody.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 160);
    throw new Error(response.ok
      ? 'The server returned a non-JSON response. Restart the application server and try again.'
      : `API request failed (${response.status} ${response.statusText})${summary ? `: ${summary}` : '.'}`);
  }
  if (!response.ok) throw new Error(body?.error?.message || body?.message || body?.error?.code || body?.code || `The API request failed (${response.status}).`);
  return body as T;
}

export async function getCurrentApiSession(): Promise<{ role: ApplicationRole; isOwner: boolean; assignedLocationReferenceCodes: string[] }> {
  return authenticatedApiRequest('/api/v1/session');
}

export async function getCurrentFirebaseIdToken(forceRefresh = false): Promise<string> {
  const user = auth.currentUser;
  if (!user) throw new Error('Sign in before requesting an API token.');
  return user.getIdToken(forceRefresh);
}

export interface LocationApiDescriptor {
  apiVersion: string;
  scope: { referenceCode: string; name: string; countryCode: string; levelName: string };
  description: string;
  links: Record<string, string>;
}

export function getLocationApiDescriptor(referenceCode: string): Promise<LocationApiDescriptor> {
  return authenticatedApiRequest(`/api/v1/locations/${encodeURIComponent(referenceCode)}/api`);
}

export interface ApiCountryOption { countryCode: string; name: string; }
export interface ApiHierarchyLevel { order: number; key: string; name: string; }
export interface ApiLocationOption {
  referenceCode: string;
  name: string;
  countryCode: string;
  levelOrder: number;
  levelName: string;
  type: string;
}

export async function listAccessibleApiCountries(): Promise<ApiCountryOption[]> {
  const result = await authenticatedApiRequest<{ items: ApiCountryOption[] }>('/api/v1/countries');
  return result.items;
}

export async function getApiCountryHierarchy(countryCode: string): Promise<ApiHierarchyLevel[]> {
  const result = await authenticatedApiRequest<{ levels: ApiHierarchyLevel[] }>(`/api/v1/countries/${encodeURIComponent(countryCode)}/schema`);
  return result.levels;
}

export async function searchAccessibleApiLocations(countryCode: string, search: string, level?: number): Promise<ApiLocationOption[]> {
  const query = new URLSearchParams({ search, limit: '50', offset: '0' });
  if (level != null) query.set('level', String(level));
  const result = await authenticatedApiRequest<{ items: ApiLocationOption[] }>(`/api/v1/countries/${encodeURIComponent(countryCode)}/locations?${query}`);
  return result.items;
}

export async function listRegisteredUsers(): Promise<RegisteredUserAccess[]> {
  const result = await authenticatedApiRequest<{ items: RegisteredUserAccess[] }>('/api/v1/admin/users');
  return result.items;
}

export async function updateRegisteredUserAccess(
  uid: string,
  input: { role: ApplicationRole; status: 'active' | 'disabled'; assignedCountryCodes: string[]; assignedLocationReferenceCodes: string[] },
): Promise<void> {
  await authenticatedApiRequest(`/api/v1/admin/users/${encodeURIComponent(uid)}/access`, {
    method: 'PATCH',
    body: JSON.stringify(input),
  });
}

export interface MachineApiClient {
  uid: string; name: string; description?: string; status: string; key_prefix?: string;
  assignedEconomicZones: string[]; assignedRegionalBlocks: string[];
  scopes: string[]; assignedCountryCodes: string[]; assignedLocationReferenceCodes: string[];
  requests_per_minute: number; daily_quota: number; expires_at?: string; last_used_at?: string; created_at: string;
}

export async function listMachineApiClients(): Promise<MachineApiClient[]> {
  const result = await authenticatedApiRequest<{ items: MachineApiClient[] }>('/api/v1/admin/api-clients'); return result.items;
}

export interface ApiGeographicScopeCatalog {
  economicZones: Array<{ code: string; name: string; countryCodes: string[] }>;
  regionalBlocks: Array<{ code: string; name: string; countryCodes: string[] }>;
  countries: Array<{ countryCode: string; name: string; referenceCode: string | null }>;
}

export interface ApiScopeLocationOption {
  referenceCode: string; name: string; levelName: string; levelOrder: number; countryCode: string; parentPath: string;
}

export function getApiGeographicScopeCatalog(): Promise<ApiGeographicScopeCatalog> {
  return authenticatedApiRequest('/api/v1/admin/api-scope-catalog');
}

export async function searchApiScopeLocations(countryCode: string, search: string, levelOrder: number, parentReferenceCode?: string): Promise<{ items: ApiScopeLocationOption[]; total: number; truncated: boolean }> {
  const query = new URLSearchParams({ countryCode, level: String(levelOrder) });
  if (search) query.set('search', search);
  if (parentReferenceCode) query.set('parentReferenceCode', parentReferenceCode);
  return authenticatedApiRequest(`/api/v1/admin/api-scope-locations?${query}`);
}

export function createMachineApiClient(input: { name: string; description?: string; scopes: string[]; assignedEconomicZones: string[]; assignedRegionalBlocks: string[]; assignedCountryCodes: string[]; assignedLocationReferenceCodes: string[]; requestsPerMinute: number; dailyQuota: number; expiresAt?: string }): Promise<{ clientUid: string; apiKey: string; scopes: string[]; warning: string }> {
  return authenticatedApiRequest('/api/v1/admin/api-clients', { method: 'POST', body: JSON.stringify(input) });
}

export function revokeMachineApiClient(uid: string): Promise<void> {
  return authenticatedApiRequest(`/api/v1/admin/api-clients/${encodeURIComponent(uid)}/revoke`, { method: 'POST' });
}
