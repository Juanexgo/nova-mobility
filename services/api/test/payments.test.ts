import { test } from 'node:test';
import assert from 'node:assert/strict';
import { BookingService } from '../src/booking.service';
import { DriverService } from '../src/driver/driver.service';
import { RealtimeHub } from '../src/realtime/realtime.hub';
import { TripService } from '../src/trips/trip.service';
import { PaymentService } from '../src/payments/payment.service';

const riderSession = 'rider_session_example_123456789';
const driverSession = 'driver_session_example_12345678';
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
  const payments = new PaymentService({ path: ':memory:', trips, now: () => clock });
  return { booking, driver, trips, payments, advance: (ms: number) => (clock += ms) };
}

function approve(driver: DriverService, owner: string) {
  driver.profile(owner, profile);
  driver.vehicle(owner, vehicle);
  driver.documents(owner);
  driver.submit(owner);
  driver.review(owner, { decision: 'approve' });
  driver.availability(owner, { online: true });
}

/** Drives the real trip state machine up to IN_PROGRESS or COMPLETED. */
async function newTrip(
  env: ReturnType<typeof setup>,
  { complete = true, approved = false } = {},
) {
  const rider = env.booking.owner(riderSession);
  const driverOwner = env.driver.owner(driverSession);
  if (!approved) approve(env.driver, driverOwner);
  const route = (await env.booking.routes(rider, coordinates, 'demo')).routes[0];
  const quote = env.booking.quote(rider, { routeId: route.id, category: 'nova' });
  const trip = env.trips.request(rider, { quoteId: quote.id, originLabel: 'Centro', destinationLabel: 'Norte' });
  env.trips.driverDecision(driverOwner, trip.id, { decision: 'accept' });
  env.trips.driverAction(driverOwner, trip.id, { action: 'enroute' });
  env.trips.driverAction(driverOwner, trip.id, { action: 'arrived' });
  const pin = env.trips.get(rider, trip.id).pin!;
  env.trips.driverAction(driverOwner, trip.id, { action: 'verify', pin });
  env.trips.driverAction(driverOwner, trip.id, { action: 'start' });
  if (complete) env.trips.driverAction(driverOwner, trip.id, { action: 'complete' });
  return { rider, driverOwner, trip, pin };
}

test('payment uses the server trip amount, ignores client amounts and keeps one payment per trip', async () => {
  const env = setup();
  try {
    const { rider, trip } = await newTrip(env);
    const payment = env.payments.create(rider, { tripId: trip.id, method: 'test_card', amountMinor: 1 });
    assert.equal(payment.amountMinor, trip.fare.amountMinor);
    assert.equal(payment.status, 'AUTHORIZED');
    assert.equal(payment.provider, 'sandbox');
    assert.equal(payment.synthetic, true);
    assert.equal(env.payments.create(rider, { tripId: trip.id, method: 'test_card' }).id, payment.id);
    assert.throws(() => env.payments.create(rider, { tripId: trip.id, method: 'cash' }), status(409));
    assert.throws(() => env.payments.create(rider, { tripId: trip.id, method: 'bitcoin' }), status(400));
    assert.equal(env.payments.list(rider).payments.length, 1);
  } finally {
    env.payments.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});

test('capture requires a completed trip, posts a balanced ledger once and credits the driver', async () => {
  const env = setup();
  try {
    const { rider, driverOwner, trip } = await newTrip(env, { complete: false });
    const payment = env.payments.create(rider, { tripId: trip.id, method: 'cash' });
    assert.equal(payment.status, 'PAYMENT_PENDING');
    assert.throws(() => env.payments.capture(rider, payment.id), status(409));
    env.trips.driverAction(driverOwner, trip.id, { action: 'complete' });
    const captured = env.payments.capture(rider, payment.id);
    assert.equal(captured.status, 'CAPTURED');
    assert.equal(env.payments.capture(rider, payment.id).status, 'CAPTURED');
    const balance = env.payments.balance(driverOwner);
    assert.equal(balance.availableMinor, payment.netMinor);
    assert.equal(balance.movements.length, 1);
    const reconciliation = env.payments.reconcile();
    assert.equal(reconciliation.unbalanced.length, 0);
    assert.equal(reconciliation.debits, reconciliation.credits);
    assert.equal(reconciliation.debits, payment.amountMinor);
    assert.equal(env.payments.ledger.balance('platform_commission'), payment.commissionMinor - payment.taxMinor);
    assert.equal(env.payments.ledger.balance('tax_payable'), payment.taxMinor);
  } finally {
    env.payments.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});

test('payments are owner scoped and invalid transitions are rejected', async () => {
  const env = setup();
  try {
    const { rider } = await newTrip(env);
    const otherRider = env.booking.owner('rider_session_other_123456789');
    const payment = env.payments.create(rider, { tripId: env.trips.list(rider).trips[0].id, method: 'test_card' });
    assert.throws(() => env.payments.get(otherRider, payment.id), status(404));
    assert.throws(() => env.payments.capture(otherRider, payment.id), status(404));
    assert.throws(() => env.payments.refund(rider, payment.id), status(409));
    assert.equal(env.payments.cancel(rider, payment.id).status, 'CANCELLED');
    assert.throws(() => env.payments.capture(rider, payment.id), status(409));
    assert.throws(() => env.payments.cancel(otherRider, payment.id), status(404));
  } finally {
    env.payments.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});

test('refund reverses the ledger and sandbox payouts move only available balance', async () => {
  const env = setup();
  try {
    const { rider, driverOwner, trip } = await newTrip(env);
    const payment = env.payments.create(rider, { tripId: trip.id, method: 'test_card' });
    const captured = env.payments.capture(rider, payment.id);
    const net = captured.netMinor;
    assert.equal(env.payments.balance(driverOwner).availableMinor, net);
    assert.throws(() => env.payments.payout(driverOwner, { amountMinor: net + 1, idempotencyKey: 'payout_key_1234567890' }), status(409));
    const paid = env.payments.payout(driverOwner, { amountMinor: net, idempotencyKey: 'payout_key_1234567890' });
    assert.equal(paid.availableMinor, 0);
    assert.equal(paid.payouts.length, 1);
    assert.equal(paid.payouts[0].status, 'PAID_SANDBOX');
    assert.equal(paid.payouts[0].amountMinor, net);
    assert.equal(env.payments.payout(driverOwner, { amountMinor: net, idempotencyKey: 'payout_key_1234567890' }).payouts.length, 1);
    assert.throws(() => env.payments.payout(driverOwner, { amountMinor: 100, idempotencyKey: 'payout_key_1234567890' }), status(409));
    // The driver was already paid out, so the sandbox refund cannot overdraw.
    assert.throws(() => env.payments.refund(rider, payment.id), status(409));
    assert.equal(env.payments.reconcile().unbalanced.length, 0);
  } finally {
    env.payments.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});

test('refund before payout restores zero balance and is idempotent', async () => {
  const env = setup();
  try {
    const { rider, driverOwner, trip } = await newTrip(env);
    const payment = env.payments.create(rider, { tripId: trip.id, method: 'test_card' });
    env.payments.capture(rider, payment.id);
    const refunded = env.payments.refund(rider, payment.id);
    assert.equal(refunded.status, 'REFUNDED');
    assert.equal(env.payments.balance(driverOwner).availableMinor, 0);
    assert.equal(env.payments.refund(rider, payment.id).status, 'REFUNDED');
    assert.equal(env.payments.reconcile().unbalanced.length, 0);
    assert.equal(env.payments.ledger.balance('platform_commission'), 0);
    assert.equal(env.payments.ledger.balance('tax_payable'), 0);
  } finally {
    env.payments.close();
    env.trips.close();
    env.driver.close();
    env.booking.close();
  }
});
