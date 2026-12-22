import {
  getOwnerApiPausedUntilMs,
  isOwnerApiPaused,
  pauseOwnerApiFromResponse,
  parseRetryAfterMs,
} from './ownerApiRateLimit';

export class PlatformApiError extends Error {
  public readonly status: number;
  public readonly retryAfterMs: number | null;
  public readonly isRateLimit: boolean;
  public readonly isAuthError: boolean;
  public readonly isServerError: boolean;

  constructor(
    message: string,
    opts: { status: number; retryAfterMs?: number | null },
  ) {
    super(message);
    this.name = 'PlatformApiError';
    this.status = opts.status;
    this.retryAfterMs = opts.retryAfterMs ?? null;
    this.isRateLimit = opts.status === 429;
    this.isAuthError = opts.status === 401 || opts.status === 403;
    this.isServerError = opts.status >= 500;
  }
}

const inFlightGetRequests = new Map<string, Promise<unknown>>();
const shortGetCache = new Map<string, { value: unknown; expiresAt: number }>();

/** Strip volatile cache-buster query params (`_=<ts>`) for canonical single-flight keys. */
export function canonicalPlatformRequestKey(path: string): string {
  const [pathname, search = ''] = path.split('?');
  if (!search) return pathname;
  const params = new URLSearchParams(search);
  params.delete('_');
  const rest = params.toString();
  return rest ? `${pathname}?${rest}` : pathname;
}

export function getPlatformCooldownRemainingMs(): number {
  return Math.max(0, getOwnerApiPausedUntilMs() - Date.now());
}

export async function runSingleFlightPlatformGet<T>(
  path: string,
  executor: () => Promise<T>,
  options?: { cacheTtlMs?: number; bypassCache?: boolean },
): Promise<T> {
  const key = canonicalPlatformRequestKey(path);

  if (isOwnerApiPaused()) {
    const remaining = getPlatformCooldownRemainingMs();
    throw new PlatformApiError(
      `Platform API rate-limited. Retry in ${Math.max(1, Math.ceil(remaining / 1000))}s.`,
      { status: 429, retryAfterMs: remaining },
    );
  }

  if (!options?.bypassCache && options?.cacheTtlMs && options.cacheTtlMs > 0) {
    const cached = shortGetCache.get(key);
    if (cached && cached.expiresAt > Date.now()) {
      return cached.value as T;
    }
  }

  const existing = inFlightGetRequests.get(key);
  if (existing) {
    return existing as Promise<T>;
  }

  const promise = executor()
    .then((result) => {
      if (options?.cacheTtlMs && options.cacheTtlMs > 0) {
        shortGetCache.set(key, { value: result, expiresAt: Date.now() + options.cacheTtlMs });
      }
      return result;
    })
    .finally(() => {
      inFlightGetRequests.delete(key);
    });

  inFlightGetRequests.set(key, promise);
  return promise;
}

export function handlePlatformHttpFailure(
  res: { status: number; headers?: { get?: (name: string) => string | null } },
  payload: { error?: string } | null | undefined,
  fallbackMessage: string,
): never {
  if (res.status === 429) {
    const retryHeader = res.headers?.get?.('Retry-After') ?? null;
    const retryAfterMs = parseRetryAfterMs(retryHeader) ?? 60_000;
    pauseOwnerApiFromResponse(retryHeader, 60_000);
    throw new PlatformApiError(
      payload?.error || `Too many platform requests. Retry in ${Math.max(1, Math.ceil(retryAfterMs / 1000))}s.`,
      { status: 429, retryAfterMs },
    );
  }
  throw new PlatformApiError(payload?.error || fallbackMessage, { status: res.status });
}

export function resetPlatformRequestLifecycleForTests(): void {
  inFlightGetRequests.clear();
  shortGetCache.clear();
}
