import {
  BadRequestException,
  ConflictException,
  NotFoundException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import type { TripService } from '../trips/trip.service';
import { LedgerService, type LedgerEntryInput, type LedgerMovement } from './ledger.service';

export type PaymentMethod = 'cash' | 'test_card';
export type PaymentStatus =
  | 'PAYMENT_PENDING'
  | 'AUTHORIZED'
  | 'CAPTURED'
  | 'CANCELLED'
  | 'FAILED'
  | 'REFUNDED'
  | 'DISPUTED';

interface PaymentPayload {
  driver: string | null;
  amountMinor: number;
  commissionMinor: number;
  netMinor: number;
  taxMinor: number;
  provider: 'sandbox';
  providerReference: string;
  createdAt: string;
  updatedAt: string;
  capturedAt?: string;
  refundedAt?: string;
}

interface PaymentRow {
  id: string;
  rider: string;
  driver: string | null;
  trip_id: string;
  method: PaymentMethod;
  status: PaymentStatus;
  amount: number;
  payload: string;
  created: number;
  updated: number;
}

interface PayoutRow {
  id: string;
  driver: string;
  idempotency_key: string;
  amount: number;
  status: string;
  payload: string;
  created: number;
}

export interface PaymentView {
  id: string;
  tripId: string;
  method: PaymentMethod;
  status: PaymentStatus;
  amountMinor: number;
  currency: 'MXN';
  commissionMinor: number;
  netMinor: number;
  taxMinor: number;
  provider: 'sandbox';
  synthetic: true;
  createdAt: string;
  updatedAt: string;
  capturedAt?: string;
  refundedAt?: string;
}

export interface BalanceView {
  availableMinor: number;
  pendingMinor: number;
  currency: 'MXN';
  synthetic: true;
  movements: LedgerMovement[];
  payouts: Array<{ id: string; amountMinor: number; status: string; createdAt: string }>;
  bankAccount: null;
  note: string;
}

const PAYMENT_RETENTION_MS = 90 * 86_400_000;

export interface PaymentServiceOptions {
  path?: string;
  trips: TripService;
  now?: () => number;
}

/**
 * Sandbox payment lifecycle over a double-entry ledger. There is no card
 * processing, no Stripe account and no money movement: `sandbox` is explicit in
 * every record. Ledger postings happen only when a completed trip is captured.
 */
export class PaymentService {
  readonly db: DatabaseSync;
  readonly ledger: LedgerService;
  private readonly trips: TripService;
  private readonly now: () => number;

  constructor(options: PaymentServiceOptions) {
    this.trips = options.trips;
    this.now = options.now ?? Date.now;
    const path = options.path ?? 'work/payments.sqlite';
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.db = new DatabaseSync(path);
    this.db.exec(`PRAGMA journal_mode=WAL;
      CREATE TABLE IF NOT EXISTS payments(
        id TEXT PRIMARY KEY, rider TEXT NOT NULL, driver TEXT, trip_id TEXT NOT NULL,
        method TEXT NOT NULL, status TEXT NOT NULL, amount INTEGER NOT NULL,
        payload TEXT NOT NULL, created INTEGER NOT NULL, updated INTEGER NOT NULL);
      CREATE UNIQUE INDEX IF NOT EXISTS payments_trip ON payments(trip_id);
      CREATE TABLE IF NOT EXISTS payouts(
        id TEXT PRIMARY KEY, driver TEXT NOT NULL, idempotency_key TEXT NOT NULL,
        amount INTEGER NOT NULL, status TEXT NOT NULL, payload TEXT NOT NULL, created INTEGER NOT NULL,
        UNIQUE(driver, idempotency_key));`);
    this.ledger = new LedgerService(this.db, this.now);
    this.prune();
  }

  close(): void {
    this.db.close();
  }

  onModuleDestroy(): void {
    this.close();
  }

  owner(session: unknown): string {
    return this.trips.owner(session);
  }

  private prune(): void {
    this.db.prepare('DELETE FROM payments WHERE created<?').run(this.now() - PAYMENT_RETENTION_MS);
  }

  private input(body: unknown): Record<string, unknown> {
    if (!body || typeof body !== 'object' || Array.isArray(body))
      throw new BadRequestException('Solicitud inválida.');
    return body as Record<string, unknown>;
  }

  private paymentRow(id: string): PaymentRow | undefined {
    return this.db.prepare('SELECT * FROM payments WHERE id=?').get(id) as PaymentRow | undefined;
  }

  private owned(owner: string, id: string): PaymentRow {
    const row = this.paymentRow(id);
    if (!row || row.rider !== owner) throw new NotFoundException('Pago no encontrado para esta sesión.');
    return row;
  }

  private view(row: PaymentRow): PaymentView {
    const payload = JSON.parse(row.payload) as PaymentPayload;
    return {
      id: row.id,
      tripId: row.trip_id,
      method: row.method,
      status: row.status,
      amountMinor: row.amount,
      currency: 'MXN',
      commissionMinor: payload.commissionMinor,
      netMinor: payload.netMinor,
      taxMinor: payload.taxMinor,
      provider: 'sandbox',
      synthetic: true,
      createdAt: payload.createdAt,
      updatedAt: payload.updatedAt,
      ...(payload.capturedAt ? { capturedAt: payload.capturedAt } : {}),
      ...(payload.refundedAt ? { refundedAt: payload.refundedAt } : {}),
    };
  }

  private update(row: PaymentRow, status: PaymentStatus, payload: PaymentPayload): PaymentRow {
    const updated = this.now();
    payload.updatedAt = new Date(updated).toISOString();
    this.db
      .prepare('UPDATE payments SET status=?,payload=?,updated=? WHERE id=?')
      .run(status, JSON.stringify(payload), updated, row.id);
    return { ...row, status, payload: JSON.stringify(payload), updated };
  }

  private readonly driverAccount = (owner: string) => `driver_payable:${owner}`;

  create(riderOwner: string, raw: unknown): PaymentView {
    const body = this.input(raw);
    if (typeof body.tripId !== 'string' || !body.tripId)
      throw new BadRequestException('Falta tripId.');
    if (body.method !== 'cash' && body.method !== 'test_card')
      throw new BadRequestException('Método de pago sandbox inválido.');
    const method = body.method;
    const source = this.trips.paymentSource(riderOwner, body.tripId);
    if (!source.driver)
      throw new ConflictException('El viaje aún no tiene conductor asignado.');
    if (!['DRIVER_ASSIGNED', 'DRIVER_EN_ROUTE', 'DRIVER_ARRIVED', 'PASSENGER_VERIFIED', 'IN_PROGRESS', 'COMPLETED'].includes(source.status))
      throw new ConflictException('El viaje no admite un pago en este estado.');
    const existing = this.db
      .prepare('SELECT * FROM payments WHERE trip_id=?')
      .get(source.tripId) as PaymentRow | undefined;
    if (existing) {
      if (existing.method !== method) throw new ConflictException('El viaje ya tiene un pago con otro método.');
      return this.view(existing);
    }
    const status: PaymentStatus = method === 'test_card' ? 'AUTHORIZED' : 'PAYMENT_PENDING';
    const id = randomUUID();
    const at = new Date(this.now()).toISOString();
    const payload: PaymentPayload = {
      driver: source.driver,
      amountMinor: source.amountMinor,
      commissionMinor: source.commissionMinor,
      netMinor: source.netMinor,
      taxMinor: source.taxMinor,
      provider: 'sandbox',
      providerReference: `sandbox-${id.slice(0, 8)}`,
      createdAt: at,
      updatedAt: at,
    };
    this.db
      .prepare(
        'INSERT INTO payments(id,rider,driver,trip_id,method,status,amount,payload,created,updated)VALUES(?,?,?,?,?,?,?,?,?,?)',
      )
      .run(id, riderOwner, source.driver, source.tripId, method, status, source.amountMinor, JSON.stringify(payload), this.now(), this.now());
    return this.view(this.paymentRow(id)!);
  }

  get(riderOwner: string, id: string): PaymentView {
    return this.view(this.owned(riderOwner, id));
  }

  list(riderOwner: string): { payments: PaymentView[] } {
    this.prune();
    const rows = this.db
      .prepare('SELECT * FROM payments WHERE rider=? ORDER BY created DESC LIMIT 20')
      .all(riderOwner) as unknown as PaymentRow[];
    return { payments: rows.map((row) => this.view(row)) };
  }

  cancel(riderOwner: string, id: string): PaymentView {
    const row = this.owned(riderOwner, id);
    if (row.status === 'CANCELLED') return this.view(row);
    if (row.status !== 'AUTHORIZED' && row.status !== 'PAYMENT_PENDING')
      throw new ConflictException('Este pago ya no se puede cancelar en sandbox.');
    const payload = JSON.parse(row.payload) as PaymentPayload;
    return this.view(this.update(row, 'CANCELLED', payload));
  }

  capture(riderOwner: string, id: string): PaymentView {
    let row = this.owned(riderOwner, id);
    if (row.status === 'CAPTURED') return this.view(row);
    if (row.status !== 'AUTHORIZED' && row.status !== 'PAYMENT_PENDING')
      throw new ConflictException('El pago no está autorizado para captura.');
    const payload = JSON.parse(row.payload) as PaymentPayload;
    const source = this.trips.paymentSource(riderOwner, row.trip_id);
    if (source.status !== 'COMPLETED')
      throw new ConflictException('Solo se captura el pago de un viaje completado.');
    if (!source.driver || !payload.driver)
      throw new ConflictException('El viaje no tiene conductor para liquidar.');
    const platformMinor = payload.commissionMinor - payload.taxMinor;
    if (platformMinor < 0)
      throw new ConflictException('La comisión no cubre el impuesto del escenario; revisa las reglas.');
    const entries: LedgerEntryInput[] = [
      { account: 'payment_clearing', direction: 'debit', amountMinor: payload.amountMinor },
      { account: this.driverAccount(payload.driver), direction: 'credit', amountMinor: payload.netMinor },
    ];
    if (payload.taxMinor > 0)
      entries.push({ account: 'tax_payable', direction: 'credit', amountMinor: payload.taxMinor });
    if (platformMinor > 0)
      entries.push({ account: 'platform_commission', direction: 'credit', amountMinor: platformMinor });
    // The ledger reference makes a retried capture a no-op for accounting.
    this.ledger.post(`payment:${row.id}:capture`, 'trip_payment', entries);
    payload.capturedAt = new Date(this.now()).toISOString();
    row = this.update(row, 'CAPTURED', payload);
    return this.view(row);
  }

  refund(riderOwner: string, id: string): PaymentView {
    const row = this.owned(riderOwner, id);
    if (row.status === 'REFUNDED') return this.view(row);
    if (row.status !== 'CAPTURED')
      throw new ConflictException('Solo se reembolsa un pago capturado.');
    const payload = JSON.parse(row.payload) as PaymentPayload;
    if (!payload.driver) throw new ConflictException('El pago no tiene conductor asociado.');
    this.ledger.ensureNoOverdraft(this.driverAccount(payload.driver), payload.netMinor);
    const platformMinor = payload.commissionMinor - payload.taxMinor;
    const entries: LedgerEntryInput[] = [
      { account: this.driverAccount(payload.driver), direction: 'debit', amountMinor: payload.netMinor },
      { account: 'payment_clearing', direction: 'credit', amountMinor: payload.amountMinor },
    ];
    if (payload.taxMinor > 0)
      entries.push({ account: 'tax_payable', direction: 'debit', amountMinor: payload.taxMinor });
    if (platformMinor > 0)
      entries.push({ account: 'platform_commission', direction: 'debit', amountMinor: platformMinor });
    this.ledger.post(`payment:${row.id}:refund`, 'trip_refund', entries);
    payload.refundedAt = new Date(this.now()).toISOString();
    return this.view(this.update(row, 'REFUNDED', payload));
  }

  adminSummary(): { total: number; captured: number; refunded: number; authorized: number } {
    const rows = this.db
      .prepare('SELECT status, COUNT(*) AS n FROM payments GROUP BY status')
      .all() as unknown as Array<{ status: string; n: number }>;
    const byStatus = new Map(rows.map((row) => [row.status, row.n]));
    return {
      total: rows.reduce((sum, row) => sum + row.n, 0),
      captured: byStatus.get('CAPTURED') ?? 0,
      refunded: byStatus.get('REFUNDED') ?? 0,
      authorized: byStatus.get('AUTHORIZED') ?? 0,
    };
  }

  adminList(): Array<{ id: string; tripId: string; method: string; status: string; amountMinor: number; createdAt: string }> {
    this.prune();
    const rows = this.db
      .prepare('SELECT id,trip_id,method,status,amount,created FROM payments ORDER BY created DESC LIMIT 100')
      .all() as unknown as Array<{ id: string; trip_id: string; method: string; status: string; amount: number; created: number }>;
    return rows.map((row) => ({
      id: row.id,
      tripId: row.trip_id,
      method: row.method,
      status: row.status,
      amountMinor: row.amount,
      createdAt: new Date(row.created).toISOString(),
    }));
  }

  balance(driverOwner: string): BalanceView {
    const account = this.driverAccount(driverOwner);
    const pending = this.db
      .prepare(
        "SELECT COALESCE(SUM(amount),0) AS n FROM payments WHERE driver=? AND status='AUTHORIZED'",
      )
      .get(driverOwner) as { n: number };
    const payouts = this.db
      .prepare('SELECT * FROM payouts WHERE driver=? ORDER BY created DESC LIMIT 20')
      .all(driverOwner) as unknown as PayoutRow[];
    return {
      availableMinor: this.ledger.balance(account),
      pendingMinor: pending.n,
      currency: 'MXN',
      synthetic: true,
      movements: this.ledger.movements(account),
      payouts: payouts.map((row) => ({
        id: row.id,
        amountMinor: row.amount,
        status: row.status,
        createdAt: new Date(row.created).toISOString(),
      })),
      bankAccount: null,
      note: 'Saldo y liquidaciones de sandbox. No hay transferencia bancaria real ni cuenta vinculada; requiere proveedor autorizado.',
    };
  }

  payout(driverOwner: string, raw: unknown): BalanceView {
    const body = this.input(raw);
    const amount = body.amountMinor;
    const key = body.idempotencyKey;
    if (!Number.isSafeInteger(amount) || (amount as number) <= 0)
      throw new BadRequestException('Importe de liquidación inválido.');
    if (typeof key !== 'string' || !/^[a-zA-Z0-9_-]{16,128}$/.test(key))
      throw new BadRequestException('Se requiere idempotencyKey válida.');
    const prior = this.db
      .prepare('SELECT * FROM payouts WHERE driver=? AND idempotency_key=?')
      .get(driverOwner, key) as PayoutRow | undefined;
    if (prior) {
      if (prior.amount !== amount) throw new ConflictException('La clave de idempotencia pertenece a otra liquidación.');
      return this.balance(driverOwner);
    }
    const account = this.driverAccount(driverOwner);
    this.ledger.ensureNoOverdraft(account, amount as number);
    const id = randomUUID();
    this.ledger.post(`payout:${id}`, 'driver_payout', [
      { account, direction: 'debit', amountMinor: amount as number },
      { account: 'payout_clearing', direction: 'credit', amountMinor: amount as number },
    ]);
    const payload = JSON.stringify({ currency: 'MXN', synthetic: true, provider: 'sandbox', bankAccount: null });
    this.db
      .prepare('INSERT INTO payouts(id,driver,idempotency_key,amount,status,payload,created)VALUES(?,?,?,?,?,?,?)')
      .run(id, driverOwner, key, amount as number, 'PAID_SANDBOX', payload, this.now());
    return this.balance(driverOwner);
  }

  reconcile() {
    return this.ledger.reconcile();
  }
}
