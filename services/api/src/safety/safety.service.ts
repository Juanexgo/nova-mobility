import {
  BadRequestException,
  ConflictException,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { randomUUID, timingSafeEqual } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import type { TripService } from '../trips/trip.service';

export type IncidentCategory = 'safety' | 'accident' | 'harassment' | 'lost_item' | 'payment' | 'other';
export type IncidentSeverity = 'low' | 'medium' | 'high' | 'critical';
export type IncidentStatus = 'OPEN' | 'TRIAGED' | 'RESOLVED' | 'DISMISSED';
export type TicketStatus = 'OPEN' | 'ANSWERED' | 'CLOSED';

const CATEGORIES: IncidentCategory[] = ['safety', 'accident', 'harassment', 'lost_item', 'payment', 'other'];
const SEVERITIES: IncidentSeverity[] = ['low', 'medium', 'high', 'critical'];
const INCIDENT_TARGETS: IncidentStatus[] = ['TRIAGED', 'RESOLVED', 'DISMISSED'];

interface IncidentRow {
  id: string; owner: string; trip_id: string | null; category: IncidentCategory;
  severity: IncidentSeverity; status: IncidentStatus; payload: string; created: number; updated: number;
}
interface TicketRow {
  id: string; owner: string; trip_id: string | null; status: TicketStatus;
  payload: string; created: number; updated: number;
}
interface TicketMessage { id: string; author: 'user' | 'support'; body: string; at: string }
interface IncidentPayload { description: string; reporterRole: 'rider' | 'driver' | null; adminNote: string | null }
interface TicketPayload { subject: string; messages: TicketMessage[] }

export interface IncidentView {
  id: string; tripId: string | null; category: IncidentCategory; severity: IncidentSeverity;
  status: IncidentStatus; description: string; reporterRole: 'rider' | 'driver' | null;
  adminNote: string | null; createdAt: string; updatedAt: string;
}
export interface TicketView {
  id: string; tripId: string | null; status: TicketStatus; subject: string;
  messages: TicketMessage[]; createdAt: string; updatedAt: string;
}

export interface SafetyServiceOptions {
  path?: string;
  trips: TripService;
  adminKey?: string;
  now?: () => number;
}

/**
 * Safety incidents, support tickets and an audit trail for the local sandbox.
 * Admin access is a single local key, not RBAC or a production identity system.
 */
export class SafetyService {
  readonly db: DatabaseSync;
  private readonly trips: TripService;
  private readonly adminKey: string;
  private readonly now: () => number;

  constructor(options: SafetyServiceOptions) {
    this.trips = options.trips;
    this.adminKey = options.adminKey ?? process.env.NOVA_ADMIN_KEY ?? '';
    this.now = options.now ?? Date.now;
    const path = options.path ?? 'work/safety.sqlite';
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.db = new DatabaseSync(path);
    this.db.exec(`PRAGMA journal_mode=WAL;
      CREATE TABLE IF NOT EXISTS incidents(
        id TEXT PRIMARY KEY, owner TEXT NOT NULL, trip_id TEXT, category TEXT NOT NULL,
        severity TEXT NOT NULL, status TEXT NOT NULL, payload TEXT NOT NULL,
        created INTEGER NOT NULL, updated INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS incidents_owner ON incidents(owner, created);
      CREATE TABLE IF NOT EXISTS support_tickets(
        id TEXT PRIMARY KEY, owner TEXT NOT NULL, trip_id TEXT, status TEXT NOT NULL,
        payload TEXT NOT NULL, created INTEGER NOT NULL, updated INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS tickets_owner ON support_tickets(owner, created);
      CREATE TABLE IF NOT EXISTS audit_log(
        id TEXT PRIMARY KEY, actor TEXT NOT NULL, actor_kind TEXT NOT NULL,
        action TEXT NOT NULL, target TEXT, metadata TEXT NOT NULL DEFAULT '{}', created INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS audit_created ON audit_log(created);`);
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

  private input(body: unknown): Record<string, unknown> {
    if (!body || typeof body !== 'object' || Array.isArray(body)) throw new BadRequestException('Solicitud inválida.');
    return body as Record<string, unknown>;
  }

  private text(body: Record<string, unknown>, key: string, min: number, max: number): string {
    const value = body[key];
    if (typeof value !== 'string' || value.trim().length < min || value.length > max || /[\u0000-\u0008\u000b\u000c\u000e-\u001f]/.test(value))
      throw new BadRequestException(`Campo inválido: ${key}`);
    return value.trim();
  }

  private tripId(body: Record<string, unknown>, owner: string): { tripId: string | null; role: 'rider' | 'driver' | null } {
    if (body.tripId === undefined || body.tripId === null) return { tripId: null, role: null };
    if (typeof body.tripId !== 'string' || !body.tripId) throw new BadRequestException('tripId inválido.');
    const role = this.trips.roleInTrip(owner, body.tripId);
    if (!role) throw new NotFoundException('Viaje no encontrado para esta sesión.');
    return { tripId: body.tripId, role };
  }

  private audit(actor: string, actorKind: 'admin' | 'session', action: string, target?: string, metadata: Record<string, unknown> = {}): void {
    this.db
      .prepare('INSERT INTO audit_log(id,actor,actor_kind,action,target,metadata,created)VALUES(?,?,?,?,?,?,?)')
      .run(randomUUID(), actor, actorKind, action, target ?? null, JSON.stringify(metadata), this.now());
  }

  adminAuthorize(key: unknown): void {
    if (!this.adminKey || this.adminKey.length < 16)
      throw new ServiceUnavailableException('Acceso de administración local no configurado. Define NOVA_ADMIN_KEY.');
    if (typeof key !== 'string') throw new UnauthorizedException('Se requiere clave de administración local.');
    const expected = Buffer.from(this.adminKey);
    const received = Buffer.from(key);
    if (expected.length !== received.length || !timingSafeEqual(expected, received))
      throw new UnauthorizedException('Clave de administración inválida.');
  }

  private incidentView(row: IncidentRow): IncidentView {
    const payload = JSON.parse(row.payload) as IncidentPayload;
    return {
      id: row.id,
      tripId: row.trip_id,
      category: row.category,
      severity: row.severity,
      status: row.status,
      description: payload.description,
      reporterRole: payload.reporterRole,
      adminNote: payload.adminNote,
      createdAt: new Date(row.created).toISOString(),
      updatedAt: new Date(row.updated).toISOString(),
    };
  }

  private ticketView(row: TicketRow): TicketView {
    const payload = JSON.parse(row.payload) as TicketPayload;
    return {
      id: row.id,
      tripId: row.trip_id,
      status: row.status,
      subject: payload.subject,
      messages: payload.messages,
      createdAt: new Date(row.created).toISOString(),
      updatedAt: new Date(row.updated).toISOString(),
    };
  }

  report(owner: string, raw: unknown): IncidentView {
    const body = this.input(raw);
    if (!CATEGORIES.includes(body.category as IncidentCategory))
      throw new BadRequestException('Categoría de incidencia inválida.');
    const severity = (body.severity ?? 'medium') as IncidentSeverity;
    if (!SEVERITIES.includes(severity)) throw new BadRequestException('Severidad inválida.');
    const description = this.text(body, 'description', 10, 1000);
    const { tripId, role } = this.tripId(body, owner);
    const id = randomUUID();
    const payload: IncidentPayload = { description, reporterRole: role, adminNote: null };
    this.db
      .prepare('INSERT INTO incidents(id,owner,trip_id,category,severity,status,payload,created,updated)VALUES(?,?,?,?,?,?,?,?,?)')
      .run(id, owner, tripId, body.category as string, severity, 'OPEN', JSON.stringify(payload), this.now(), this.now());
    this.audit(owner, 'session', 'incident.reported', id, { category: body.category, severity, withTrip: tripId !== null });
    return this.incidentView(this.db.prepare('SELECT * FROM incidents WHERE id=?').get(id) as unknown as IncidentRow);
  }

  incidents(owner: string): { incidents: IncidentView[] } {
    const rows = this.db
      .prepare('SELECT * FROM incidents WHERE owner=? ORDER BY created DESC LIMIT 50')
      .all(owner) as unknown as IncidentRow[];
    return { incidents: rows.map((row) => this.incidentView(row)) };
  }

  incident(owner: string, id: string): IncidentView {
    const row = this.db.prepare('SELECT * FROM incidents WHERE id=? AND owner=?').get(id, owner) as unknown as IncidentRow | undefined;
    if (!row) throw new NotFoundException('Incidencia no encontrada para esta sesión.');
    return this.incidentView(row);
  }

  createTicket(owner: string, raw: unknown): TicketView {
    const body = this.input(raw);
    const subject = this.text(body, 'subject', 4, 120);
    const message = this.text(body, 'message', 4, 2000);
    const { tripId } = this.tripId(body, owner);
    const id = randomUUID();
    const at = new Date(this.now()).toISOString();
    const payload: TicketPayload = {
      subject,
      messages: [{ id: randomUUID(), author: 'user', body: message, at }],
    };
    this.db
      .prepare('INSERT INTO support_tickets(id,owner,trip_id,status,payload,created,updated)VALUES(?,?,?,?,?,?,?)')
      .run(id, owner, tripId, 'OPEN', JSON.stringify(payload), this.now(), this.now());
    this.audit(owner, 'session', 'support.ticket_created', id, { withTrip: tripId !== null });
    return this.ticketView(this.db.prepare('SELECT * FROM support_tickets WHERE id=?').get(id) as unknown as TicketRow);
  }

  tickets(owner: string): { tickets: TicketView[] } {
    const rows = this.db
      .prepare('SELECT * FROM support_tickets WHERE owner=? ORDER BY created DESC LIMIT 50')
      .all(owner) as unknown as TicketRow[];
    return { tickets: rows.map((row) => this.ticketView(row)) };
  }

  ticket(owner: string, id: string): TicketView {
    const row = this.db.prepare('SELECT * FROM support_tickets WHERE id=? AND owner=?').get(id, owner) as unknown as TicketRow | undefined;
    if (!row) throw new NotFoundException('Ticket no encontrado para esta sesión.');
    return this.ticketView(row);
  }

  addMessage(owner: string, id: string, raw: unknown): TicketView {
    const body = this.input(raw);
    const message = this.text(body, 'message', 4, 2000);
    const row = this.db.prepare('SELECT * FROM support_tickets WHERE id=? AND owner=?').get(id, owner) as unknown as TicketRow | undefined;
    if (!row) throw new NotFoundException('Ticket no encontrado para esta sesión.');
    if (row.status === 'CLOSED') throw new ConflictException('El ticket está cerrado.');
    const payload = JSON.parse(row.payload) as TicketPayload;
    if (payload.messages.length >= 30) throw new ConflictException('Este ticket alcanzó el máximo de mensajes.');
    payload.messages.push({ id: randomUUID(), author: 'user', body: message, at: new Date(this.now()).toISOString() });
    this.db
      .prepare("UPDATE support_tickets SET payload=?,status='OPEN',updated=? WHERE id=?")
      .run(JSON.stringify(payload), this.now(), id);
    return this.ticketView({ ...row, status: 'OPEN', payload: JSON.stringify(payload), updated: this.now() });
  }

  adminIncidents(key: unknown): { incidents: IncidentView[] } {
    this.adminAuthorize(key);
    const rows = this.db
      .prepare('SELECT * FROM incidents ORDER BY created DESC LIMIT 100')
      .all() as unknown as IncidentRow[];
    return { incidents: rows.map((row) => this.incidentView(row)) };
  }

  adminIncidentStatus(key: unknown, id: string, raw: unknown): IncidentView {
    this.adminAuthorize(key);
    const body = this.input(raw);
    const status = body.status as IncidentStatus;
    if (!INCIDENT_TARGETS.includes(status)) throw new BadRequestException('Estado de incidencia inválido.');
    const note = body.note === undefined ? null : this.text(body, 'note', 2, 500);
    const row = this.db.prepare('SELECT * FROM incidents WHERE id=?').get(id) as unknown as IncidentRow | undefined;
    if (!row) throw new NotFoundException('Incidencia no encontrada.');
    if (row.status === status) return this.incidentView(row);
    if (row.status === 'RESOLVED' || row.status === 'DISMISSED')
      throw new ConflictException('La incidencia ya está cerrada.');
    const payload = JSON.parse(row.payload) as IncidentPayload;
    if (note) payload.adminNote = note;
    this.db
      .prepare('UPDATE incidents SET status=?,payload=?,updated=? WHERE id=?')
      .run(status, JSON.stringify(payload), this.now(), id);
    this.audit('admin', 'admin', 'incident.status', id, { from: row.status, to: status, withNote: note !== null });
    return this.incidentView({ ...row, status, payload: JSON.stringify(payload), updated: this.now() });
  }

  adminTickets(key: unknown): { tickets: TicketView[] } {
    this.adminAuthorize(key);
    const rows = this.db
      .prepare('SELECT * FROM support_tickets ORDER BY created DESC LIMIT 100')
      .all() as unknown as TicketRow[];
    return { tickets: rows.map((row) => this.ticketView(row)) };
  }

  adminReply(key: unknown, id: string, raw: unknown): TicketView {
    this.adminAuthorize(key);
    const body = this.input(raw);
    const message = this.text(body, 'message', 4, 2000);
    const row = this.db.prepare('SELECT * FROM support_tickets WHERE id=?').get(id) as unknown as TicketRow | undefined;
    if (!row) throw new NotFoundException('Ticket no encontrado.');
    if (row.status === 'CLOSED') throw new ConflictException('El ticket está cerrado.');
    const payload = JSON.parse(row.payload) as TicketPayload;
    if (payload.messages.length >= 30) throw new ConflictException('Este ticket alcanzó el máximo de mensajes.');
    payload.messages.push({ id: randomUUID(), author: 'support', body: message, at: new Date(this.now()).toISOString() });
    this.db
      .prepare("UPDATE support_tickets SET payload=?,status='ANSWERED',updated=? WHERE id=?")
      .run(JSON.stringify(payload), this.now(), id);
    this.audit('admin', 'admin', 'support.reply', id);
    return this.ticketView({ ...row, status: 'ANSWERED', payload: JSON.stringify(payload), updated: this.now() });
  }

  adminClose(key: unknown, id: string): TicketView {
    this.adminAuthorize(key);
    const row = this.db.prepare('SELECT * FROM support_tickets WHERE id=?').get(id) as unknown as TicketRow | undefined;
    if (!row) throw new NotFoundException('Ticket no encontrado.');
    if (row.status === 'CLOSED') return this.ticketView(row);
    this.db.prepare("UPDATE support_tickets SET status='CLOSED',updated=? WHERE id=?").run(this.now(), id);
    this.audit('admin', 'admin', 'support.closed', id);
    return this.ticketView({ ...row, status: 'CLOSED', updated: this.now() });
  }

  adminAudit(key: unknown): { entries: Array<{ id: string; actor: string; actorKind: string; action: string; target: string | null; metadata: Record<string, unknown>; at: string }> } {
    this.adminAuthorize(key);
    const rows = this.db
      .prepare('SELECT * FROM audit_log ORDER BY created DESC, rowid DESC LIMIT 100')
      .all() as unknown as Array<{ id: string; actor: string; actor_kind: string; action: string; target: string | null; metadata: string; created: number }>;
    return {
      entries: rows.map((row) => ({
        id: row.id,
        actor: row.actor,
        actorKind: row.actor_kind,
        action: row.action,
        target: row.target,
        metadata: JSON.parse(row.metadata) as Record<string, unknown>,
        at: new Date(row.created).toISOString(),
      })),
    };
  }

  adminOverview(key: unknown): {
    incidents: Record<string, number>;
    tickets: Record<string, number>;
    auditEntries: number;
  } {
    this.adminAuthorize(key);
    const count = (table: string, column: string) => {
      const rows = this.db.prepare(`SELECT ${column} AS k, COUNT(*) AS n FROM ${table} GROUP BY ${column}`).all() as unknown as Array<{ k: string; n: number }>;
      return Object.fromEntries(rows.map((row) => [row.k, row.n]));
    };
    return {
      incidents: count('incidents', 'status'),
      tickets: count('support_tickets', 'status'),
      auditEntries: (this.db.prepare('SELECT COUNT(*) AS n FROM audit_log').get() as { n: number }).n,
    };
  }
}
