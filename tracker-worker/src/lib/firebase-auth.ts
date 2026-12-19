import { createRemoteJWKSet, jwtVerify, errors } from 'jose';
import type { Env } from '../types';
import { HttpError, requireBearer } from './http';

const JWKS = createRemoteJWKSet(
  new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'),
  {
    cooldownDuration: 30_000,
    cacheMaxAge: 600_000,
  },
);

export interface FirebaseClaims {
  sub: string;
  email?: string;
  [key: string]: unknown;
}

export async function verifyFirebaseIdToken(token: string, env: Env): Promise<FirebaseClaims> {
  const projectId = env.FIREBASE_PROJECT_ID;
  if (!projectId) throw new HttpError(500, 'internal', 'Server auth is not configured.');

  try {
    const { payload } = await jwtVerify(token, JWKS, {
      issuer: `https://securetoken.google.com/${projectId}`,
      audience: projectId,
      algorithms: ['RS256'],
    });

    const sub = payload.sub;
    if (!sub || typeof sub !== 'string' || sub.length === 0 || sub.length > 128) {
      throw new HttpError(401, 'unauthenticated', 'Invalid Firebase token subject.');
    }

    return {
      ...payload,
      sub,
      email: typeof payload.email === 'string' ? payload.email : undefined,
    };
  } catch (err) {
    if (err instanceof HttpError) throw err;
    if (err instanceof errors.JWTExpired) {
      throw new HttpError(401, 'unauthenticated', 'Firebase token has expired. Please sign in again.');
    }
    if (
      err instanceof errors.JWTClaimValidationFailed ||
      err instanceof errors.JWSSignatureVerificationFailed ||
      err instanceof errors.JWSInvalid ||
      err instanceof errors.JWTInvalid
    ) {
      throw new HttpError(401, 'unauthenticated', 'Invalid Firebase ID token.');
    }
    // JWKS fetch / network / transient issues.
    const message = err instanceof Error ? err.message : String(err);
    console.error('Firebase token verification failed', message);
    throw new HttpError(503, 'unavailable', 'Could not verify Firebase token. Please try again.');
  }
}

export async function authenticate(request: Request, env: Env): Promise<{ uid: string; email?: string }> {
  const token = requireBearer(request);
  const claims = await verifyFirebaseIdToken(token, env);
  return { uid: claims.sub, email: claims.email };
}
