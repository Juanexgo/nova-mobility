import { test } from 'node:test';
import assert from 'node:assert/strict';
import { BookingService } from '../src/booking.service';
import { DriverService } from '../src/driver/driver.service';
import { RealtimeHub } from '../src/realtime/realtime.hub';
import { TripService } from '../src/trips/trip.service';
import { SafetyService } from '../src/safety/safety.service';

const riderSession = 'rider_session_example_123456789';
const otherSession = 'rider_session_other_123456789';
const coordinates = { originLat: 20.9674, originLng: -89.6237, destinationLat: 21.016, destinationLng: -89.612 };
const adminKey = 'admin_test_key_1234567890';

const status = (code: number) => (error: unknown) =>
  typeof error === 'object' && error !== null && 'getStatus' in error && (error as { getStatus: () => number }).getStatus() === code;

function setup(key: string | undefined = adminKey) {
  const clock = Date.parse('2026-12-22T18:00:00Z');
  const booking = new BookingService(':memory:', undefined, () => clock);
  const driver = new DriverService(':memory:', () => clock);
  const trips = new TripService({ path: ':memory:', hub: new RealtimeHub(), booking, driver, now: () => clock });
  const safety = new SafetyService({ path: ':memory:', trips, adminKey: key, now: () => clock });
  return { booking, driver, trips, safety };
}

async function riderTrip(env: ReturnType<typeof setup>) {
  const rider = env.booking.owner(riderSession);
  const route = (await env.booking.routes(rider, coordinates, 'demo')).routes[0];
  const quote = env.booking.quote(rider, { routeId: route.id, category: 'nova' });
  return { rider, trip: env.trips.request(rider, { quoteId: quote.id, originLabel: 'Centro', destinationLabel: 'Norte' }) };
}

test('incidents validate input, trip participation and owner isolation', async () => {
  const env = setup();
  try {
    const rider = env.booking.owner(riderSession);
    const other = env.booking.owner(otherSession);
    const simple = env.safety.report(rider, { category: 'safety', severity: 'high', description: 'Semáforo apagado en la esquina.' });
    assert.equal(simple.status, 'OPEN');
    assert.equal(simple.reporterRole, null);
    assert.throws(() => env.safety.report(rider, { category: 'invalid', description: 'Descripción suficiente.' }), status(400));
    assert.throws(() => env.safety.report(rider, { category: 'safety', description: 'corto' }), status(400));
    assert.throws(() => env.safety.report(rider, { category: 'safety', severity: 'max', description: 'Descripción suficiente.' }), status(400));
    const { trip } = await riderTrip(env);
    const linked = env.safety.report(rider, { category: 'accident', tripId: trip.id, description: 'Choque menor sin heridos en la ruta.' });
    assert.equal(linked.reporterRole, 'rider');
    assert.equal(linked.tripId, trip.id);
    assert.throws(
      () => env.safety.report(other, { category: 'safety', tripId: trip.id, description: 'Intento de acceso a viaje ajeno.' }),
      status(404),
    );
    assert.equal(env.safety.incidents(other).incidents.length, 0);
    assert.throws(() => env.safety.incident(other, simple.id), status(404));
    assert.equal(env.safety.incident(rider, simple.id).id, simple.id);
  } finally {
    env.safety.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});

test('support tickets keep a threaded conversation and close', async () => {
  const env = setup();
  try {
    const rider = env.booking.owner(riderSession);
    const other = env.booking.owner(otherSession);
    const ticket = env.safety.createTicket(rider, { subject: 'No veo mi reserva', message: 'La reserva no aparece en Actividad.' });
    assert.equal(ticket.status, 'OPEN');
    assert.equal(ticket.messages.length, 1);
    const updated = env.safety.addMessage(rider, ticket.id, { message: 'Reintenté y sigue igual.' });
    assert.equal(updated.messages.length, 2);
    assert.equal(updated.messages[updated.messages.length - 1].author, 'user');
    assert.throws(() => env.safety.ticket(other, ticket.id), status(404));
    assert.throws(() => env.safety.addMessage(other, ticket.id, { message: 'Mensaje ajeno.' }), status(404));
    const replied = env.safety.adminReply(adminKey, ticket.id, { message: 'Revisamos tu sesión local, gracias.' });
    assert.equal(replied.status, 'ANSWERED');
    assert.equal(replied.messages[replied.messages.length - 1].author, 'support');
    const closed = env.safety.adminClose(adminKey, ticket.id);
    assert.equal(closed.status, 'CLOSED');
    assert.throws(() => env.safety.addMessage(rider, ticket.id, { message: 'Otra consulta.' }), status(409));
    assert.equal(env.safety.adminClose(adminKey, ticket.id).status, 'CLOSED');
  } finally {
    env.safety.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});

test('admin access requires the local key and every admin action is audited without personal data', async () => {
  const env = setup();
  try {
    const rider = env.booking.owner(riderSession);
    const incident = env.safety.report(rider, { category: 'harassment', severity: 'critical', description: 'Descripción sensible que no debe copiarse a la auditoría.' });
    const ticket = env.safety.createTicket(rider, { subject: 'Ayuda con el viaje', message: 'Necesito apoyo con mi viaje de prueba.' });
    assert.throws(() => env.safety.adminIncidents(undefined), status(401));
    assert.throws(() => env.safety.adminIncidents('wrong_key_1234567890'), status(401));
    assert.equal(env.safety.adminIncidents(adminKey).incidents.length, 1);
    const triaged = env.safety.adminIncidentStatus(adminKey, incident.id, { status: 'TRIAGED', note: 'Revisado por soporte local.' });
    assert.equal(triaged.status, 'TRIAGED');
    assert.equal(triaged.adminNote, 'Revisado por soporte local.');
    assert.throws(() => env.safety.adminIncidentStatus(adminKey, incident.id, { status: 'INVALID' }), status(400));
    env.safety.adminIncidentStatus(adminKey, incident.id, { status: 'RESOLVED' });
    assert.throws(() => env.safety.adminIncidentStatus(adminKey, incident.id, { status: 'TRIAGED' }), status(409));
    env.safety.adminReply(adminKey, ticket.id, { message: 'Atendido en el laboratorio.' });
    const overview = env.safety.adminOverview(adminKey);
    assert.equal(overview.incidents.RESOLVED, 1);
    assert.equal(overview.tickets.ANSWERED, 1);
    assert.ok(overview.auditEntries >= 4);
    const audit = env.safety.adminAudit(adminKey).entries;
    const actions = audit.map((entry) => entry.action);
    assert.ok(actions.includes('incident.reported'));
    assert.ok(actions.includes('incident.status'));
    assert.ok(actions.includes('support.reply'));
    assert.ok(audit.every((entry) => !JSON.stringify(entry.metadata).includes('sensible')));
    assert.ok(audit.every((entry) => !JSON.stringify(entry).includes(adminKey)));
  } finally {
    env.safety.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});

test('admin access fails closed when no local key is configured', () => {
  const env = setup('');
  try {
    assert.throws(() => env.safety.adminOverview(''), status(503));
  } finally {
    env.safety.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});
