import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  NotFoundException,
} from '@nestjs/common';
import { createHmac, randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import type { BookingService } from '../booking.service';
import type { DriverService } from '../driver/driver.service';
import type { RealtimeHub } from '../realtime/realtime.hub';
import { driverEstimate } from '../pricing';
import { rankDrivers } from './dispatch';
import type {
  DriverEstimateView,
  DriverTripOffer,
  DriverTripsView,
  OfferStatus,
  TripEventView,
  TripPayload,
  TripStatus,
  TripView,
} from './types';

interface TripRow {
  id: string;
  rider: string;
  driver: string | null;
  status: TripStatus;
  payload: string;
  version: number;
  created: number;
  updated: number;
  expires: number;
}

interface OfferRow {
  id: string;
  trip_id: string;
  driver: string;
  status: OfferStatus;
  attempt: number;
  expires: number;
  created: number;
  payload: string;
}

const ACTIVE: TripStatus[] = [
  'SEARCHING_DRIVER',
  'DRIVER_ASSIGNED',
  'DRIVER_EN_ROUTE',
  'DRIVER_ARRIVED',
  'PASSENGER_VERIFIED',
  'IN_PROGRESS',
];
const CANCELLABLE: TripStatus[] = [
  'SEARCHING_DRIVER',
  'DRIVER_ASSIGNED',
  'DRIVER_EN_ROUTE',
  'DRIVER_ARRIVED',
];
const OFFER_TTL_MS = 30_000;
const SEARCH_TTL_MS = 120_000;
const PIN_ATTEMPT_LIMIT = 5;
const RETENTION_MS = 30 * 86_400_000;

/** Driver actions allowed by the trip state machine. The server is the only authority. */
const DRIVER_ACTIONS: Record<string, { from: TripStatus[]; to: TripStatus }> = {
  enroute: { from: ['DRIVER_ASSIGNED'], to: 'DRIVER_EN_ROUTE' },
  arrived: { from: ['DRIVER_EN_ROUTE'], to: 'DRIVER_ARRIVED' },
  verify: { from: ['DRIVER_ARRIVED'], to: 'PASSENGER_VERIFIED' },
  start: { from: ['PASSENGER_VERIFIED'], to: 'IN_PROGRESS' },
  complete: { from: ['IN_PROGRESS'], to: 'COMPLETED' },
};

export interface TripServiceOptions {
  path?: string;
  hub: RealtimeHub;
  booking: BookingService;
  driver: DriverService;
  now?: () => number;
}

export class TripService {
  readonly db: DatabaseSync;
  private readonly hub: RealtimeHub;
  private readonly booking: BookingService;
  private readonly driver: DriverService;
  private readonly now: () => number;
  private readonly pinSecret: string;
  private readonly maintenance: ReturnType<typeof setInterval>;

  constructor(options: TripServiceOptions) {
    this.hub = options.hub;
    this.booking = options.booking;
    this.driver = options.driver;
    this.now = options.now ?? Date.now;
    const path = options.path ?? 'work/trips.sqlite';
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.db = new DatabaseSync(path);
    this.db.exec(`PRAGMA foreign_keys=ON; PRAGMA journal_mode=WAL;
      CREATE TABLE IF NOT EXISTS trip_meta(key TEXT PRIMARY KEY,value TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS trips(
        id TEXT PRIMARY KEY, rider TEXT NOT NULL, driver TEXT,
        status TEXT NOT NULL, payload TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 0,
        created INTEGER NOT NULL, updated INTEGER NOT NULL, expires INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS trips_rider ON trips(rider, created);
      CREATE INDEX IF NOT EXISTS trips_driver ON trips(driver, updated);
      CREATE TABLE IF NOT EXISTS trip_offers(
        id TEXT PRIMARY KEY, trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
        driver TEXT NOT NULL, status TEXT NOT NULL, attempt INTEGER NOT NULL,
        expires INTEGER NOT NULL, created INTEGER NOT NULL, payload TEXT NOT NULL);
      CREATE INDEX IF NOT EXISTS offers_driver ON trip_offers(driver, status);
      CREATE INDEX IF NOT EXISTS offers_trip ON trip_offers(trip_id, attempt);
      CREATE TABLE IF NOT EXISTS trip_events(
        id TEXT PRIMARY KEY, trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
        at INTEGER NOT NULL, status TEXT NOT NULL, actor TEXT NOT NULL, detail TEXT);`);
    this.db
      .prepare('INSERT OR IGNORE INTO trip_meta(key,value)VALUES(?,?)')
      .run('pin_secret', randomBytes(32).toString('hex'));
    this.pinSecret = (
      this.db.prepare("SELECT value FROM trip_meta WHERE key='pin_secret'").get() as {
        value: string;
      }
    ).value;
    this.prune();
    this.maintenance = setInterval(() => this.prune(), 60_000);
    this.maintenance.unref();
  }

  close(): void {
    clearInterval(this.maintenance);
    this.db.close();
  }

  onModuleDestroy(): void {
    this.close();
  }

  /** Same opaque owner hash as the booking and driver services: a local partition key, not authentication. */
  owner(session: unknown): string {
    return this.booking.owner(session);
  }

  private prune(): void {
    this.db.prepare('DELETE FROM trips WHERE created<?').run(this.now() - RETENTION_MS);
  }

  private input(body: unknown): Record<string, unknown> {
    if (!body || typeof body !== 'object' || Array.isArray(body))
      throw new BadRequestException('Solicitud inválida.');
    return body as Record<string, unknown>;
  }

  private text(body: Record<string, unknown>, key: string, max = 160): string {
    const value = body[key];
    if (typeof value !== 'string' || !value.trim() || value.length > max || /[\u0000-\u001f]/.test(value))
      throw new BadRequestException(`Campo inválido: ${key}`);
    return value.trim();
  }

  private row(id: string): TripRow | undefined {
    return this.db.prepare('SELECT * FROM trips WHERE id=?').get(id) as TripRow | undefined;
  }

  private ownedTrip(owner: string, id: string): TripRow {
    const row = this.row(id);
    if (!row || (row.rider !== owner && row.driver !== owner))
      throw new NotFoundException('Viaje no encontrado para esta sesión.');
    return row;
  }

  private pinFor(tripId: string): string {
    const hex = createHmac('sha256', this.pinSecret).update(tripId).digest('hex');
    return String(parseInt(hex.slice(0, 8), 16) % 10000).padStart(4, '0');
  }

  private event(tripId: string, status: TripStatus, actor: TripEventView['actor'], detail: string): void {
    this.db
      .prepare('INSERT INTO trip_events(id,trip_id,at,status,actor,detail)VALUES(?,?,?,?,?,?)')
      .run(randomUUID(), tripId, this.now(), status, actor, detail);
  }

  private setStatus(row: TripRow, status: TripStatus, actor: TripEventView['actor'], detail: string): TripRow {
    this.db.prepare('UPDATE trips SET status=?,updated=?,version=version+1 WHERE id=?').run(status, this.now(), row.id);
    this.event(row.id, status, actor, detail);
    return { ...row, status, updated: this.now() };
  }

  private hasActiveTrip(owner: string, exceptTrip?: string): boolean {
    const placeholders = ACTIVE.map(() => '?').join(',');
    return !!this.db
      .prepare(`SELECT 1 FROM trips WHERE driver=? AND id<>? AND status IN (${placeholders})`)
      .get(owner, exceptTrip ?? '', ...ACTIVE);
  }

  private recentAssignments(owners: string[]): Map<string, number> {
    const result = new Map<string, number>();
    if (owners.length === 0) return result;
    const statement = this.db.prepare(
      'SELECT COUNT(*) AS n FROM trips WHERE driver=? AND created>=?',
    );
    for (const owner of owners) {
      result.set(owner, (statement.get(owner, this.now() - 86_400_000) as { n: number }).n);
    }
    return result;
  }

  /** Advances a searching trip: expires stale offers and creates the next one when possible. */
  private offer(tripId: string): void {
    let row = this.row(tripId);
    if (!row || row.status !== 'SEARCHING_DRIVER') return;
    if (row.expires <= this.now()) {
      this.db.prepare("UPDATE trip_offers SET status='EXPIRED' WHERE trip_id=? AND status='PENDING'").run(tripId);
      row = this.setStatus(row, 'EXPIRED', 'system', 'Sin conductor disponible en el tiempo de búsqueda.');
      this.hub.publish([row.rider], { type: 'trip.expired', tripId });
      return;
    }
    this.db
      .prepare("UPDATE trip_offers SET status='EXPIRED' WHERE trip_id=? AND status='PENDING' AND expires<=?")
      .run(tripId, this.now());
    if (this.db.prepare("SELECT 1 FROM trip_offers WHERE trip_id=? AND status='PENDING'").get(tripId)) return;
    const payload = JSON.parse(row.payload) as TripPayload;
    const first = payload.route.coordinates[0] ?? [-89.6237, 20.9674];
    const origin = { latitude: first[1], longitude: first[0] };
    const previous = new Set(
      (this.db.prepare('SELECT driver FROM trip_offers WHERE trip_id=?').all(tripId) as {
        driver: string;
      }[]).map((item) => item.driver),
    );
    const candidates = this.driver
      .onlineDrivers()
      .filter((item) => item.vehicle.category === payload.category)
      .filter((item) => !previous.has(item.owner))
      .filter((item) => !this.hasActiveTrip(item.owner));
    const ranked = rankDrivers(candidates, origin, this.recentAssignments(candidates.map((c) => c.owner)));
    if (ranked.length === 0) return;
    const chosen = ranked[0];
    const attempt = (
      this.db.prepare('SELECT COUNT(*) AS n FROM trip_offers WHERE trip_id=?').get(tripId) as { n: number }
    ).n;
    const expires = this.now() + OFFER_TTL_MS;
    this.db
      .prepare(
        'INSERT INTO trip_offers(id,trip_id,driver,status,attempt,expires,created,payload)VALUES(?,?,?,?,?,?,?,?)',
      )
      .run(
        randomUUID(),
        tripId,
        chosen.owner,
        'PENDING',
        attempt,
        expires,
        this.now(),
        JSON.stringify({
          pickupDistanceMeters: chosen.distanceMeters,
          pickupEtaSeconds: chosen.etaSeconds,
        }),
      );
    this.hub.publish([chosen.owner], {
      type: 'trip.offer',
      tripId,
      payload: { expiresAt: new Date(expires).toISOString() },
    });
    this.hub.publish([row.rider], { type: 'trip.searching', tripId, payload: { attempt } });
  }

  private maintain(row: TripRow): void {
    if (row.status === 'SEARCHING_DRIVER') this.offer(row.id);
  }

  request(owner: string, raw: unknown): TripView {
    const body = this.input(raw);
    if (typeof body.quoteId !== 'string' || !body.quoteId)
      throw new BadRequestException('Falta quoteId.');
    const originLabel = this.text(body, 'originLabel');
    const destinationLabel = this.text(body, 'destinationLabel');
    const stops = body.stops ?? [];
    if (
      !Array.isArray(stops) ||
      stops.length > 3 ||
      stops.some((value) => typeof value !== 'string' || !value.trim() || value.length > 160)
    )
      throw new BadRequestException('Paradas inválidas. Máximo tres.');
    if (
      this.db
        .prepare(`SELECT 1 FROM trips WHERE rider=? AND status IN (${ACTIVE.map(() => '?').join(',')})`)
        .get(owner, ...ACTIVE)
    )
      throw new ConflictException('Ya tienes un viaje de prueba activo.');
    const { quote, route } = this.booking.tripSource(owner, body.quoteId);
    if (quote.commissionBasisPoints === undefined || quote.commissionMinor === undefined || quote.netMinor === undefined)
      throw new ConflictException('Cotización sin datos de comisión. Vuelve a calcular el precio.');
    const id = randomUUID();
    const payload: TripPayload = {
      category: quote.category,
      originLabel,
      destinationLabel,
      stops: stops.map((value) => (value as string).trim()),
      route: {
        distanceMeters: route.distanceMeters,
        durationSeconds: route.durationSeconds,
        coordinates: route.geometry.coordinates,
      },
      fare: {
        amountMinor: quote.amountMinor,
        breakdown: quote.breakdown as unknown as Record<string, number>,
        pricingVersion: quote.pricingVersion,
        commissionBasisPoints: quote.commissionBasisPoints,
        commissionMinor: quote.commissionMinor,
        netMinor: quote.netMinor,
      },
      driver: null,
      pinAttempts: 0,
    };
    this.db
      .prepare(
        "INSERT INTO trips(id,rider,driver,status,payload,version,created,updated,expires)VALUES(?,?,NULL,'SEARCHING_DRIVER',?,0,?,?,?)",
      )
      .run(id, owner, JSON.stringify(payload), this.now(), this.now(), this.now() + SEARCH_TTL_MS);
    this.event(id, 'REQUESTED', 'rider', 'Solicitud creada desde una cotización vigente.');
    this.event(id, 'SEARCHING_DRIVER', 'system', 'Buscando conductor de prueba disponible.');
    this.hub.publish([owner], { type: 'trip.created', tripId: id });
    this.offer(id);
    return this.view(owner, this.row(id)!);
  }

  get(owner: string, id: string): TripView {
    const row = this.ownedTrip(owner, id);
    this.maintain(row);
    return this.view(owner, this.row(id)!);
  }

  list(owner: string): { trips: TripView[] } {
    this.prune();
    const rows = this.db
      .prepare('SELECT * FROM trips WHERE rider=? ORDER BY created DESC LIMIT 20')
      .all(owner) as unknown as TripRow[];
    for (const row of rows) if (ACTIVE.includes(row.status)) this.maintain(row);
    return { trips: rows.map((row) => this.view(owner, this.row(row.id)!)) };
  }

  driverView(owner: string): DriverTripsView {
    const offers = this.db
      .prepare(
        "SELECT o.*,t.status,t.payload,t.rider FROM trip_offers o JOIN trips t ON t.id=o.trip_id WHERE o.driver=? AND o.status='PENDING' ORDER BY o.created",
      )
      .all(owner) as unknown as Array<OfferRow & { status: OfferStatus; payload: string; rider: string }>;
    const result: DriverTripOffer[] = [];
    for (const offer of offers) {
      const trip = this.row(offer.trip_id);
      if (!trip) continue;
      this.maintain(trip);
      const fresh = this.db
        .prepare("SELECT * FROM trip_offers WHERE id=? AND status='PENDING' AND expires>?")
        .get(offer.id, this.now()) as OfferRow | undefined;
      if (!fresh) continue;
      result.push(this.offerView(owner, fresh));
    }
    const active = this.db
      .prepare(`SELECT * FROM trips WHERE driver=? AND status IN (${ACTIVE.map(() => '?').join(',')}) ORDER BY updated DESC LIMIT 1`)
      .get(owner, ...ACTIVE) as TripRow | undefined;
    return { offers: result, activeTrip: active ? this.view(owner, active) : null };
  }

  private offerView(owner: string, offer: OfferRow): DriverTripOffer {
    const trip = this.row(offer.trip_id)!;
    const payload = JSON.parse(trip.payload) as TripPayload;
    const meta = JSON.parse(offer.payload) as {
      pickupDistanceMeters: number | null;
      pickupEtaSeconds: number | null;
    };
    const preferences = this.driver.preferencesOf(owner);
    const estimate = driverEstimate(
      preferences,
      payload.fare.amountMinor,
      payload.route.distanceMeters / 1000,
      payload.route.durationSeconds / 60,
      payload.fare.commissionBasisPoints,
    );
    return {
      offerId: offer.id,
      expiresAt: new Date(offer.expires).toISOString(),
      attempt: offer.attempt,
      trip: {
        id: trip.id,
        category: payload.category,
        originLabel: payload.originLabel,
        destinationLabel: payload.destinationLabel,
        distanceMeters: payload.route.distanceMeters,
        durationSeconds: payload.route.durationSeconds,
        fareMinor: payload.fare.amountMinor,
        pickupDistanceMeters: meta.pickupDistanceMeters,
        pickupEtaSeconds: meta.pickupEtaSeconds,
        estimate: estimate as DriverEstimateView,
      },
    };
  }

  driverDecision(owner: string, id: string, raw: unknown): DriverTripsView {
    const body = this.input(raw);
    if (body.decision !== 'accept' && body.decision !== 'reject')
      throw new BadRequestException('Decisión inválida.');
    const decision = body.decision as 'accept' | 'reject';
    let accepted = false;
    let rider: string | null = null;
    this.db.exec('BEGIN IMMEDIATE');
    try {
      const trip = this.row(id);
      if (!trip) throw new NotFoundException('Viaje no encontrado.');
      if (trip.driver === owner && ACTIVE.includes(trip.status)) {
        this.db.exec('COMMIT');
        return this.driverView(owner);
      }
      const offer = this.db
        .prepare("SELECT * FROM trip_offers WHERE trip_id=? AND driver=? AND status='PENDING' ORDER BY attempt DESC LIMIT 1")
        .get(id, owner) as OfferRow | undefined;
      if (!offer) throw new ConflictException('No tienes una oferta vigente para este viaje.');
      if (offer.expires <= this.now()) {
        this.db.prepare("UPDATE trip_offers SET status='EXPIRED' WHERE id=?").run(offer.id);
        this.db.exec('COMMIT');
        this.offer(id);
        return this.driverView(owner);
      }
      if (trip.status !== 'SEARCHING_DRIVER')
        throw new ConflictException('El viaje ya no está disponible.');
      if (!this.driver.isAvailable(owner))
        throw new ConflictException('Conéctate en NOVA Driver antes de aceptar.');
      if (this.hasActiveTrip(owner, id))
        throw new ConflictException('Ya tienes otro viaje de prueba activo.');
      rider = trip.rider;
      if (decision === 'reject') {
        this.db.prepare("UPDATE trip_offers SET status='REJECTED' WHERE id=?").run(offer.id);
        this.db.exec('COMMIT');
        this.offer(id);
        this.hub.publish([rider, owner], { type: 'trip.rejected', tripId: id });
        return this.driverView(owner);
      }
      const info = this.driver.publicInfo(owner);
      if (!info) throw new ConflictException('Completa tu perfil y vehículo de prueba.');
      const payload = JSON.parse(trip.payload) as TripPayload;
      payload.driver = { firstName: info.firstName, vehicle: info.vehicle };
      const updated = this.db
        .prepare(
          "UPDATE trips SET driver=?,status='DRIVER_ASSIGNED',payload=?,updated=?,version=version+1 WHERE id=? AND status='SEARCHING_DRIVER'",
        )
        .run(owner, JSON.stringify(payload), this.now(), id);
      if (updated.changes !== 1) throw new ConflictException('El viaje cambió mientras decidías.');
      this.db.prepare("UPDATE trip_offers SET status='SUPERSEDED' WHERE trip_id=? AND status='PENDING'").run(id);
      this.db.prepare("UPDATE trip_offers SET status='ACCEPTED' WHERE id=?").run(offer.id);
      this.event(id, 'DRIVER_ASSIGNED', 'driver', 'Conductor de prueba asignado.');
      this.db.exec('COMMIT');
      accepted = true;
    } catch (error) {
      if (this.db.isTransaction) this.db.exec('ROLLBACK');
      throw error;
    }
    if (accepted && rider)
      this.hub.publish([rider, owner], { type: 'trip.assigned', tripId: id });
    return this.driverView(owner);
  }

  driverAction(owner: string, id: string, raw: unknown): DriverTripsView {
    const body = this.input(raw);
    const action = typeof body.action === 'string' ? body.action : '';
    const config = DRIVER_ACTIONS[action];
    if (!config) throw new BadRequestException('Acción de viaje inválida.');
    let completed: { fareMinor: number; km: number; minutes: number; commissionBps: number } | null = null;
    this.db.exec('BEGIN IMMEDIATE');
    try {
      const trip = this.row(id);
      if (!trip || trip.driver !== owner) throw new NotFoundException('Viaje no encontrado para esta sesión.');
      if (!config.from.includes(trip.status))
        throw new ConflictException(`No puedes pasar de ${trip.status} con esa acción.`);
      const payload = JSON.parse(trip.payload) as TripPayload;
      if (action === 'verify') {
        const pin = typeof body.pin === 'string' ? body.pin.trim() : '';
        if (!/^\d{4}$/.test(pin)) throw new BadRequestException('El PIN debe tener cuatro dígitos.');
        const expected = Buffer.from(this.pinFor(trip.id));
        const received = Buffer.from(pin);
        const matches = expected.length === received.length && timingSafeEqual(expected, received);
        if (!matches) {
          payload.pinAttempts += 1;
          this.db.prepare('UPDATE trips SET payload=? WHERE id=?').run(JSON.stringify(payload), id);
          if (payload.pinAttempts >= PIN_ATTEMPT_LIMIT)
            throw new HttpException('Demasiados intentos de PIN. Cancela el viaje o pide ayuda.', 429);
          throw new ForbiddenException('PIN incorrecto. Pídelo de nuevo al pasajero.');
        }
      }
      this.db
        .prepare('UPDATE trips SET status=?,payload=?,updated=?,version=version+1 WHERE id=?')
        .run(config.to, JSON.stringify(payload), this.now(), id);
      this.event(id, config.to, 'driver', `Acción del conductor: ${action}.`);
      if (action === 'complete') {
        completed = {
          fareMinor: payload.fare.amountMinor,
          km: payload.route.distanceMeters / 1000,
          minutes: Math.max(1, Math.round(payload.route.durationSeconds / 60)),
          commissionBps: payload.fare.commissionBasisPoints,
        };
        const estimate = driverEstimate(
          this.driver.preferencesOf(owner),
          completed.fareMinor,
          completed.km,
          completed.minutes,
          completed.commissionBps,
        );
        // Idempotent by record id: a retried completion cannot duplicate income.
        this.driver.recordTripEarning(owner, {
          id: `trip-${trip.id}`,
          grossMinor: completed.fareMinor,
          passengerKm: completed.km,
          emptyKm: 0,
          onlineMinutes: completed.minutes,
          effectiveMinutes: completed.minutes,
          tripId: trip.id,
        });
        this.event(
          id,
          'COMPLETED',
          'system',
          `Ganancia operativa estimada: ${estimate.operatingProfitMinor} centavos MXN. Escenario sintético.`,
        );
      }
      this.db.exec('COMMIT');
    } catch (error) {
      if (this.db.isTransaction) this.db.exec('ROLLBACK');
      throw error;
    }
    const trip = this.row(id)!;
    this.hub.publish([trip.rider, owner], {
      type: 'trip.status',
      tripId: id,
      payload: { status: trip.status },
    });
    return this.driverView(owner);
  }

  adminSummary(): { active: number; completed: number; cancelled: number; expired: number } {
    this.prune();
    const rows = this.db
      .prepare('SELECT status, COUNT(*) AS n FROM trips GROUP BY status')
      .all() as unknown as Array<{ status: string; n: number }>;
    const byStatus = new Map(rows.map((row) => [row.status, row.n]));
    const sum = (statuses: string[]) => statuses.reduce((total, status) => total + (byStatus.get(status) ?? 0), 0);
    return {
      active: sum(ACTIVE),
      completed: byStatus.get('COMPLETED') ?? 0,
      cancelled: byStatus.get('CANCELLED') ?? 0,
      expired: byStatus.get('EXPIRED') ?? 0,
    };
  }

  adminList(): Array<{ id: string; status: TripStatus; category: string; originLabel: string; destinationLabel: string; amountMinor: number; driverAssigned: boolean; createdAt: string }> {
    this.prune();
    const rows = this.db
      .prepare('SELECT * FROM trips ORDER BY created DESC LIMIT 100')
      .all() as unknown as TripRow[];
    return rows.map((row) => {
      const payload = JSON.parse(row.payload) as TripPayload;
      return {
        id: row.id,
        status: row.status,
        category: payload.category,
        originLabel: payload.originLabel,
        destinationLabel: payload.destinationLabel,
        amountMinor: payload.fare.amountMinor,
        driverAssigned: row.driver !== null,
        createdAt: new Date(row.created).toISOString(),
      };
    });
  }

  /** Role of an owner inside a trip, for safety reports. Null when unrelated. */
  roleInTrip(owner: string, tripId: string): 'rider' | 'driver' | null {
    const row = this.row(tripId);
    if (!row) return null;
    if (row.rider === owner) return 'rider';
    if (row.driver === owner) return 'driver';
    return null;
  }

  /** Payment data for the trip's rider. The fare, commission and tax stay server-owned. */
  paymentSource(owner: string, tripId: string): {
    tripId: string;
    rider: string;
    driver: string | null;
    status: TripStatus;
    amountMinor: number;
    commissionMinor: number;
    netMinor: number;
    taxMinor: number;
  } {
    const row = this.row(tripId);
    if (!row || row.rider !== owner) throw new NotFoundException('Viaje no encontrado para esta sesión.');
    const payload = JSON.parse(row.payload) as TripPayload;
    return {
      tripId: row.id,
      rider: row.rider,
      driver: row.driver,
      status: row.status,
      amountMinor: payload.fare.amountMinor,
      commissionMinor: payload.fare.commissionMinor,
      netMinor: payload.fare.netMinor,
      taxMinor: payload.fare.breakdown.taxMinor ?? 0,
    };
  }

  cancel(owner: string, id: string): TripView {
    this.db.exec('BEGIN IMMEDIATE');
    let row: TripRow;
    try {
      const trip = this.row(id);
      if (!trip || trip.rider !== owner)
        throw new NotFoundException('Viaje no encontrado para esta sesión.');
      if (!CANCELLABLE.includes(trip.status))
        throw new ConflictException('El viaje ya no se puede cancelar en este estado.');
      this.db
        .prepare("UPDATE trips SET status='CANCELLED',updated=?,version=version+1 WHERE id=?")
        .run(this.now(), id);
      this.db.prepare("UPDATE trip_offers SET status='SUPERSEDED' WHERE trip_id=? AND status='PENDING'").run(id);
      this.event(id, 'CANCELLED', 'rider', 'Cancelado por el pasajero de prueba.');
      this.db.exec('COMMIT');
      row = this.row(id)!;
    } catch (error) {
      if (this.db.isTransaction) this.db.exec('ROLLBACK');
      throw error;
    }
    this.hub.publish([row.rider, row.driver], { type: 'trip.cancelled', tripId: id });
    return this.view(owner, row);
  }

  private view(owner: string, row: TripRow): TripView {
    if (row.rider !== owner && row.driver !== owner)
      throw new NotFoundException('Viaje no encontrado para esta sesión.');
    const rider = row.rider === owner;
    const payload = JSON.parse(row.payload) as TripPayload;
    const events = (
      this.db
        .prepare('SELECT at,status,actor FROM trip_events WHERE trip_id=? ORDER BY at, rowid LIMIT 50')
        .all(row.id) as Array<{ at: number; status: TripStatus; actor: TripEventView['actor'] }>
    ).map((item) => ({
      at: new Date(item.at).toISOString(),
      status: item.status,
      actor: item.actor,
    }));
    if (rider) {
      return {
        id: row.id,
        role: 'rider',
        status: row.status,
        category: payload.category,
        currency: 'MXN',
        originLabel: payload.originLabel,
        destinationLabel: payload.destinationLabel,
        stops: payload.stops,
        route: {
          distanceMeters: payload.route.distanceMeters,
          durationSeconds: payload.route.durationSeconds,
        },
        fare: {
          amountMinor: payload.fare.amountMinor,
          breakdown: payload.fare.breakdown,
          pricingVersion: payload.fare.pricingVersion,
        },
        pin: this.pinFor(row.id),
        driver: payload.driver,
        createdAt: new Date(row.created).toISOString(),
        updatedAt: new Date(row.updated).toISOString(),
        events,
      };
    }
    const estimate = driverEstimate(
      this.driver.preferencesOf(owner),
      payload.fare.amountMinor,
      payload.route.distanceMeters / 1000,
      payload.route.durationSeconds / 60,
      payload.fare.commissionBasisPoints,
    );
    return {
      id: row.id,
      role: 'driver',
      status: row.status,
      category: payload.category,
      currency: 'MXN',
      originLabel: payload.originLabel,
      destinationLabel: payload.destinationLabel,
      stops: payload.stops,
      route: {
        distanceMeters: payload.route.distanceMeters,
        durationSeconds: payload.route.durationSeconds,
        coordinates: payload.route.coordinates,
      },
      fare: {
        amountMinor: payload.fare.amountMinor,
        pricingVersion: payload.fare.pricingVersion,
        commissionMinor: estimate.commissionMinor,
        netMinor: estimate.netMinor,
      },
      driver: payload.driver,
      createdAt: new Date(row.created).toISOString(),
      updatedAt: new Date(row.updated).toISOString(),
      events,
    };
  }
}
