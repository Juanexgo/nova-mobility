import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app';

process.env.NOVA_DB_PATH = ':memory:';
process.env.NOVA_DRIVER_DB_PATH = ':memory:';
process.env.NOVA_TRIPS_DB_PATH = ':memory:';
process.env.NOVA_PAYMENTS_DB_PATH = ':memory:';
process.env.NOVA_SAFETY_DB_PATH = ':memory:';
process.env.NOVA_ACCESS_LOG = 'off';
process.env.NOVA_ADMIN_KEY = 'admin_test_key_1234567890';

test('admin HTTP surface requires the local key and aggregates sandbox data', async () => {
  const app = await createApp();
  await app.listen(0, '127.0.0.1');
  const base = await app.getUrl();
  const headers = { 'x-nova-admin': process.env.NOVA_ADMIN_KEY! };
  try {
    assert.equal((await fetch(`${base}/admin/overview`)).status, 401);
    assert.equal(
      (await fetch(`${base}/admin/overview`, { headers: { 'x-nova-admin': 'wrong_key_1234567890' } })).status,
      401,
    );
    const overview = await fetch(`${base}/admin/overview`, { headers });
    assert.equal(overview.status, 200);
    const data = (await overview.json()) as {
      incidents: Record<string, number>;
      tickets: Record<string, number>;
      auditEntries: number;
      drivers: { total: number; online: number };
      payments: { total: number; captured: number };
      trips: { active: number; completed: number };
    };
    assert.equal(typeof data.drivers.total, 'number');
    assert.equal(typeof data.payments.total, 'number');
    assert.equal(typeof data.trips.active, 'number');
    assert.equal(typeof data.auditEntries, 'number');
    const drivers = (await (await fetch(`${base}/admin/drivers`, { headers })).json()) as { drivers: unknown[] };
    assert.ok(Array.isArray(drivers.drivers));
    const payments = (await (await fetch(`${base}/admin/payments`, { headers })).json()) as {
      payments: unknown[];
      reconciliation: { unbalanced: string[] };
    };
    assert.ok(Array.isArray(payments.payments));
    assert.equal(payments.reconciliation.unbalanced.length, 0);
    const trips = (await (await fetch(`${base}/admin/trips`, { headers })).json()) as { trips: unknown[] };
    assert.ok(Array.isArray(trips.trips));
    assert.equal((await fetch(`${base}/admin/drivers`, { headers: { 'x-nova-admin': 'wrong_key_1234567890' } })).status, 401);
  } finally {
    await app.close();
    delete process.env.NOVA_ADMIN_KEY;
    for (const key of ['NOVA_DB_PATH', 'NOVA_DRIVER_DB_PATH', 'NOVA_TRIPS_DB_PATH', 'NOVA_PAYMENTS_DB_PATH', 'NOVA_SAFETY_DB_PATH', 'NOVA_ACCESS_LOG']) delete process.env[key];
  }
});
