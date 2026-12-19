import type { Env } from './types';
import { corsPreflight, errorResponse, json, resolveCorsOrigin, withCors } from './lib/http';
import { handleStartSession } from './handlers/startSession';
import { handleSubmitAttendance } from './handlers/submitAttendance';
import { handleCloseSession } from './handlers/closeSession';
import { handleGenerateQuiz } from './handlers/generateQuiz';

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const origin = resolveCorsOrigin(request, env);
    if (request.method === 'OPTIONS') return corsPreflight(request, env);

    try {
      const url = new URL(request.url);
      const path = url.pathname.replace(/\/+$/, '') || '/';

      if (request.method === 'GET' && (path === '/' || path === '/health')) {
        return withCors(json({ ok: true, service: 'classtrack-worker' }), origin);
      }

      if (request.method === 'POST' && (path === '/startSession' || path === '/api/startSession')) {
        return withCors(await handleStartSession(request, env), origin);
      }
      if (request.method === 'POST' && (path === '/submitAttendance' || path === '/api/submitAttendance')) {
        return withCors(await handleSubmitAttendance(request, env), origin);
      }
      if (request.method === 'POST' && (path === '/closeSession' || path === '/api/closeSession')) {
        return withCors(await handleCloseSession(request, env), origin);
      }
      if (request.method === 'POST' && (path === '/generateQuiz' || path === '/api/generateQuiz')) {
        return withCors(await handleGenerateQuiz(request, env), origin);
      }

      return withCors(json({ error: { code: 'not-found', message: 'Not found.' } }, { status: 404 }), origin);
    } catch (err) {
      return errorResponse(err, origin);
    }
  },
} satisfies ExportedHandler<Env>;
