import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import WebSocket from 'ws';
import { BookingService } from '../src/booking.service';
import { DriverService } from '../src/driver/driver.service';
import { RealtimeHub } from '../src/realtime/realtime.hub';
import { RealtimeGateway } from '../src/realtime/realtime.gateway';
import { TripService } from '../src/trips/trip.service';
import { haversineMeters, rankDrivers, type DispatchVehicle } from '../src/trips/dispatch';

const riderSession = 'rider_session_example_123456789';
const driverSession = 'driver_session_example_12345678';
const otherDriverSession = 'driver_session_other_1234567890';
const coordinates = { originLat: 20.9674, originLng: -89.6237, destinationLat: 21.016, destinationLng: -89.612 };
const profile = { firstName: 'Ana', lastName: 'Ejemplo', phone: '+529991234567', city: 'merida' };
const vehicle = { make: 'NOVA', model: 'Demo', year: 2025, plate: 'DEMO123', color: 'Plata', seats: 4, category: 'nova' as const };
const status = (code: number) => (error: unknown) =>
  typeof error === 'object' && error !== null && 'getStatus' in error && (error as { getStatus: () => number }).getStatus() === code;

function setup() {
  let clock = Date.parse('2026-12-21T18:00:00Z');
  const booking = new BookingService(':memory:', undefined, () => clock);
  const driver = new DriverService(':memory:', () => clock);
  const hub = new RealtimeHub();
  const trips = new TripService({ path: ':memory:', hub, booking, driver, now: () => clock });
  return { booking, driver, hub, trips, advance: (ms: number) => (clock += ms) };
}

function approve(driver: DriverService, owner: string) {
  driver.profile(owner, profile);
  driver.vehicle(owner, vehicle);
  driver.documents(owner);
  driver.submit(owner);
  driver.review(owner, { decision: 'approve' });
  driver.availability(owner, { online: true });
}

async function riderQuote(booking: BookingService, owner: string) {
  const route = (await booking.routes(owner, coordinates, 'demo')).routes[0];
  return booking.quote(owner, { routeId: route.id, category: 'nova' });
}

test('rider request offers the ranked driver and the server owns every trip transition', async () => {
  const { booking, driver, trips } = setup();
  try {
    const rider = booking.owner(riderSession);
    const driverOwner = driver.owner(driverSession);
    approve(driver, driverOwner);
    const quote = await riderQuote(booking, rider);
    const trip = trips.request(rider, { quoteId: quote.id, originLabel: 'Centro', destinationLabel: 'Norte' });
    assert.equal(trip.status, 'SEARCHING_DRIVER');
    assert.equal(trip.driver, null);
    assert.match(trip.pin!, /^\d{4}$/);
    const offers = trips.driverView(driverOwner).offers;
    assert.equal(offers.length, 1);
    assert.equal(offers[0].trip.id, trip.id);
    assert.equal(offers[0].trip.estimate.commissionMinor, Math.round((offers[0].trip.fareMinor * 1500) / 10000));
    const assigned = trips.driverDecision(driverOwner, trip.id, { decision: 'accept' });
    assert.equal(assigned.activeTrip?.status, 'DRIVER_ASSIGNED');
    assert.equal(assigned.activeTrip?.fare.commissionMinor, offers[0].trip.estimate.commissionMinor);
    assert.equal((assigned.activeTrip as unknown as Record<string, unknown>).pin, undefined);
    const riderView = trips.get(rider, trip.id);
    assert.equal(riderView.driver?.firstName, 'Ana');
    assert.equal(riderView.driver?.vehicle.plate, 'DEMO123');
    assert.match(riderView.pin!, /^\d{4}$/);
    // Out-of-order transitions are rejected by the server state machine.
    assert.throws(() => trips.driverAction(driverOwner, trip.id, { action: 'start' }), status(409));
    assert.throws(() => trips.driverAction(driverOwner, trip.id, { action: 'arrived' }), status(409));
    trips.driverAction(driverOwner, trip.id, { action: 'enroute' });
    trips.driverAction(driverOwner, trip.id, { action: 'arrived' });
    const wrongPin = riderView.pin === '0000' ? '0001' : '0000';
    assert.throws(() => trips.driverAction(driverOwner, trip.id, { action: 'verify', pin: wrongPin }), status(403));
    const verified = trips.driverAction(driverOwner, trip.id, { action: 'verify', pin: riderView.pin! });
    assert.equal(verified.activeTrip?.status, 'PASSENGER_VERIFIED');
    trips.driverAction(driverOwner, trip.id, { action: 'start' });
    const done = trips.driverAction(driverOwner, trip.id, { action: 'complete' });
    assert.equal(done.activeTrip, null);
    const earnings = driver.earnings(driverOwner, 'day');
    assert.equal(earnings.tripCount, 1);
    assert.equal(earnings.grossMinor, trip.fare.amountMinor);
    assert.equal(earnings.synthetic, true);
    assert.throws(() => trips.driverAction(driverOwner, trip.id, { action: 'complete' }), status(409));
    assert.equal(driver.earnings(driverOwner, 'day').tripCount, 1);
  } finally {
    trips.close();
    driver.close();
    booking.close();
  }
});

test('rejected and expired offers pass to the next driver and an unanswered search expires', async () => {
  const { booking, driver, trips, advance } = setup();
  try {
    const rider = booking.owner(riderSession);
    const one = driver.owner(driverSession);
    const two = driver.owner(otherDriverSession);
    approve(driver, one);
    approve(driver, two);
    const quote = await riderQuote(booking, rider);
    const trip = trips.request(rider, { quoteId: quote.id, originLabel: 'Centro', destinationLabel: 'Norte' });
    const first = trips.driverView(one).offers.length ? one : two;
    const second = first === one ? two : one;
    assert.equal(trips.driverView(first).offers.length, 1);
    assert.equal(trips.driverView(second).offers.length, 0);
    trips.driverDecision(first, trip.id, { decision: 'reject' });
    assert.equal(trips.driverView(first).offers.length, 0);
    assert.equal(trips.driverView(second).offers.length, 1);
    advance(31_000);
    trips.get(rider, trip.id);
    assert.equal(trips.driverView(second).offers.length, 0);
    advance(91_000);
    assert.equal(trips.get(rider, trip.id).status, 'EXPIRED');
  } finally {
    trips.close();
    driver.close();
    booking.close();
  }
});

test('trips are owner scoped and only the rider can cancel before the trip starts', async () => {
  const { booking, driver, trips } = setup();
  try {
    const rider = booking.owner(riderSession);
    const otherRider = booking.owner('rider_session_other_123456789');
    const driverOwner = driver.owner(driverSession);
    approve(driver, driverOwner);
    const quote = await riderQuote(booking, rider);
    const trip = trips.request(rider, { quoteId: quote.id, originLabel: 'Centro', destinationLabel: 'Norte' });
    assert.throws(() => trips.get(otherRider, trip.id), status(404));
    assert.throws(() => trips.driverAction(driverOwner, trip.id, { action: 'enroute' }), status(404));
    assert.throws(() => trips.cancel(driverOwner, trip.id), status(404));
    const cancelled = trips.cancel(rider, trip.id);
    assert.equal(cancelled.status, 'CANCELLED');
    assert.throws(() => trips.cancel(rider, trip.id), status(409));
    assert.equal(trips.driverView(driverOwner).offers.length, 0);
  } finally {
    trips.close();
    driver.close();
    booking.close();
  }
});

test('dispatch ranking is deterministic: distance first, then balancing, then stable owner order', () => {
  const make = (owner: string, latitude?: number, longitude?: number) => ({
    owner,
    firstName: owner.toUpperCase(),
    vehicle: vehicle as DispatchVehicle,
    ...(latitude === undefined ? {} : { latitude, longitude }),
  });
  const origin = { latitude: 20.9674, longitude: -89.6237 };
  assert.ok(haversineMeters(origin, { latitude: 21.016, longitude: -89.612 }) > 5_000);
  const near = make('b', 20.97, -89.62);
  const far = make('a', 21.02, -89.61);
  const ranked = rankDrivers([far, near], origin);
  assert.equal(ranked[0].owner, 'b');
  assert.ok(ranked[0].distanceMeters! < ranked[1].distanceMeters!);
  assert.ok(ranked[0].etaSeconds! > 0);
  // A nearby driver who just got trips can be demoted to spread the workload.
  const balanced = rankDrivers([near, far], origin, new Map([['b', 10]]));
  assert.equal(balanced[0].owner, 'a');
  // Drivers without a published location are ranked last.
  const unknown = make('c');
  assert.equal(rankDrivers([unknown, near], origin)[0].owner, 'b');
});

function next(ws: WebSocket): Promise<Record<string, any>> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('timeout esperando mensaje WS')), 4_000);
    ws.once('message', (data) => {
      clearTimeout(timer);
      resolve(JSON.parse(data.toString()) as Record<string, any>);
    });
  });
}

function closed(ws: WebSocket): Promise<{ code: number; reason: string }> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('timeout esperando cierre WS')), 4_000);
    ws.once('close', (code, reason) => {
      clearTimeout(timer);
      resolve({ code, reason: reason.toString() });
    });
  });
}

test('realtime channel pushes sequenced events, answers ping and never mutates state', async () => {
  const { booking, driver, hub, trips } = setup();
  const gateway = new RealtimeGateway(hub, trips);
  const server: Server = createServer();
  gateway.attach(server);
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', () => resolve()));
  const port = (server.address() as AddressInfo).port;
  const url = `ws://127.0.0.1:${port}/realtime?session=${driverSession}`;
  const sockets: WebSocket[] = [];
  try {
    const a = new WebSocket(url);
    sockets.push(a);
    const welcome = await next(a);
    assert.equal(welcome.type, 'welcome');
    assert.equal(typeof welcome.seq, 'number');
    const pushed = next(a);
    hub.publish([driver.owner(driverSession)], { type: 'trip.offer', tripId: 'trip-1' });
    const message = await pushed;
    assert.equal(message.type, 'event');
    assert.equal(message.event.type, 'trip.offer');
    assert.equal(message.event.tripId, 'trip-1');
    assert.ok(message.event.seq > welcome.seq);
    a.send(JSON.stringify({ type: 'ping' }));
    assert.equal((await next(a)).type, 'pong');
    // Unknown (state-changing) messages are ignored: the next answer is still the ping.
    a.send(JSON.stringify({ type: 'trip.accept', tripId: 'trip-1' }));
    a.send(JSON.stringify({ type: 'ping' }));
    assert.equal((await next(a)).type, 'pong');
    // A peer socket does not receive another owner's events.
    const b = new WebSocket(url);
    sockets.push(b);
    await next(b);
    const eventForA = next(a);
    hub.publish([driver.owner(driverSession)], { type: 'trip.status', tripId: 'trip-1' });
    assert.equal((await eventForA).event.type, 'trip.status');
  } finally {
    for (const socket of sockets) socket.close();
    await new Promise<void>((resolve) => server.close(() => resolve()));
    trips.close();
    driver.close();
    booking.close();
  }
});

test('realtime channel caps duplicate connections, rate limits floods and rejects foreign origins', async () => {
  const { booking, driver, hub, trips } = setup();
  const gateway = new RealtimeGateway(hub, trips);
  const server: Server = createServer();
  gateway.attach(server);
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', () => resolve()));
  const port = (server.address() as AddressInfo).port;
  const url = `ws://127.0.0.1:${port}/realtime?session=${driverSession}`;
  const sockets: WebSocket[] = [];
  try {
    const first = new WebSocket(url);
    sockets.push(first);
    await next(first);
    const second = new WebSocket(url);
    sockets.push(second);
    await next(second);
    const third = new WebSocket(url);
    sockets.push(third);
    await next(third);
    const closedFirst = await closed(first);
    assert.equal(closedFirst.code, 4000);
    // Flooding one socket is cut off instead of buffering without limit.
    const flood = closed(second);
    for (let i = 0; i < 30; i++) second.send(JSON.stringify({ type: 'ping' }));
    assert.equal((await flood).code, 4008);
    // A foreign browser Origin cannot open the channel.
    const foreign = new WebSocket(url, { origin: 'https://untrusted.example' });
    sockets.push(foreign);
    const rejected = await new Promise<boolean>((resolve) => {
      foreign.once('error', () => resolve(true));
      foreign.once('open', () => resolve(false));
    });
    assert.equal(rejected, true);
    // An invalid session is rejected in the handshake.
    const anonymous = new WebSocket(`ws://127.0.0.1:${port}/realtime?session=short`);
    sockets.push(anonymous);
    const anonymousRejected = await new Promise<boolean>((resolve) => {
      anonymous.once('error', () => resolve(true));
      anonymous.once('open', () => resolve(false));
    });
    assert.equal(anonymousRejected, true);
  } finally {
    for (const socket of sockets) socket.close();
    await new Promise<void>((resolve) => server.close(() => resolve()));
    trips.close();
    driver.close();
    booking.close();
  }
});
