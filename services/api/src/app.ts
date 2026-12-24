import 'reflect-metadata';
import { randomUUID } from 'node:crypto';
import { Controller, Get, Header, Inject, Module } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { BookingModule } from './booking/booking.module';
import { TripsModule } from './trips/trips.module';
import { PaymentsModule } from './payments/payments.module';
import { SafetyModule } from './safety/safety.module';
import { AdminModule } from './admin/admin.module';
import { Metrics } from './observability/metrics';
import { openapi } from './openapi';

@Controller()
class RootController {
  constructor(@Inject(Metrics) private readonly metrics: Metrics) {}
  @Get('openapi.json') docs() { return openapi; }
  @Get('health') health() { return { status: 'ok', environment: 'local-sandbox', realDispatch: false, realPayments: false, driverSandbox: true, realtimeSandbox: true, paymentSandbox: true, safetySandbox: true }; }
  @Get('metrics')
  @Header('Content-Type', 'text/plain; version=0.0.4; charset=utf-8')
  metricsText() { return this.metrics.render(); }
}

@Module({ imports: [BookingModule, TripsModule, PaymentsModule, SafetyModule, AdminModule], controllers: [RootController], providers: [Metrics] })
export class AppModule {}

export async function createApp() {
  if (process.env.NODE_ENV === 'production' || process.env.APP_ENV === 'production') throw new Error('This local sandbox API is forbidden in production.');
  const app = await NestFactory.create(AppModule, { logger: ['warn', 'error'] });
  const metrics = app.get(Metrics);
  // Observability first: only method, path (no query), status and timing are recorded.
  app.use((req: { method: string; path: string; headers: Record<string, string | undefined> }, res: { statusCode: number; setHeader: (name: string, value: string) => void; on: (event: 'finish', listener: () => void) => void }, next: () => void) => {
    const started = process.hrtime.bigint();
    const incoming = req.headers['x-request-id'];
    const requestId = typeof incoming === 'string' && /^[A-Za-z0-9._:-]{8,64}$/.test(incoming) ? incoming : randomUUID();
    res.setHeader('x-request-id', requestId);
    res.on('finish', () => {
      const seconds = Number(process.hrtime.bigint() - started) / 1e9;
      metrics.observe(req.method, res.statusCode, seconds);
      if (process.env.NOVA_ACCESS_LOG !== 'off') {
        // JSON access log with no headers, bodies, sessions, tokens or coordinates.
        process.stdout.write(JSON.stringify({ level: 'info', event: 'http_request', requestId, method: req.method, path: req.path, status: res.statusCode, durationMs: Math.round(seconds * 1000) }) + '\n');
      }
    });
    next();
  });
  const limits = new Map<string, { at: number; count: number }>();
  app.use((req: { headers: Record<string, string | undefined> }, res: { status: (n: number) => { json: (v: unknown) => void } }, next: () => void) => { const origin = req.headers.origin; if (origin && !['http://127.0.0.1:8787', 'http://localhost:8787', 'http://127.0.0.1:3000', 'http://localhost:3000'].includes(origin)) { res.status(403).json({ statusCode: 403, message: 'Origen no autorizado para la API local.' }); return; } const key = req.headers['x-nova-session'] ?? 'anonymous'; const now = Date.now(); const entry = limits.get(key); if (entry && now - entry.at < 60000) { entry.count++; if (entry.count > 120) { res.status(429).json({ statusCode: 429, message: 'Demasiadas solicitudes locales. Reintenta en un minuto.' }); return; } } else { if (limits.size > 500) limits.clear(); limits.set(key, { at: now, count: 1 }); } next(); });
  app.enableCors({ origin: ['http://127.0.0.1:8787', 'http://localhost:8787', 'http://127.0.0.1:3000', 'http://localhost:3000'], methods: ['GET', 'POST', 'OPTIONS'], allowedHeaders: ['Content-Type', 'x-nova-session', 'x-nova-admin'] });
  return app;
}
