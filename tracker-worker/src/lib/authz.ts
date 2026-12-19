import type { AuthUser, Env, Role } from '../types';
import { HttpError } from './http';
import { authenticate } from './firebase-auth';
import { getDocument } from './firestore';

export async function requireAuth(request: Request, env: Env): Promise<{ uid: string; email?: string }> {
  return authenticate(request, env);
}

export async function requireRole(env: Env, uid: string, role: Role): Promise<AuthUser> {
  const user = await getDocument(env, `users/${uid}`);
  if (!user) throw new HttpError(403, 'permission-denied', 'User profile was not found.');
  const actual = user.role;
  if (actual !== role) {
    const message = role === 'teacher'
      ? 'Only teachers can perform this action.'
      : 'Only students can perform this action.';
    throw new HttpError(403, 'permission-denied', message);
  }
  return { uid, email: typeof user.email === 'string' ? user.email : undefined, role };
}

export async function requireAuthRole(request: Request, env: Env, role: Role): Promise<AuthUser> {
  const { uid, email } = await authenticate(request, env);
  const user = await requireRole(env, uid, role);
  return { ...user, email: email ?? user.email };
}
