import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app';

process.env.NOVA_DB_PATH = ':memory:';
process.env.NOVA_DRIVER_DB_PATH = ':memory:';
process.env.NOVA_TRIPS_DB_PATH = ':memory:';
process.env.NOVA_PAYMENTS_DB_PATH = ':memory:';
process.env.NOVA_SAFETY_DB_PATH = ':memory:';
process.env.NOVA_ACCESS_LOG = 'off';

test('request ids are validated or generated and metrics expose no private data', async () => {
  const app = await createApp();
  await app.listen(0, '127.0.0.1');
  const base = await app.getUrl();
  try {
    const health = await fetch(`${base}/health`, { headers: { 'x-request-id': 'req-test-12345678' } });
    assert.equal(health.status, 200);
    assert.equal(health.headers.get('x-request-id'), 'req-test-12345678');
    const invalid = await fetch(`${base}/health`, { headers: { 'x-request-id': 'bad id with spaces' } });
    const generated = invalid.headers.get('x-request-id');
    assert.ok(generated && generated !== 'bad id with spaces');
    assert.match(generated, /^[A-Za-z0-9._:-]{8,64}$/);
    // Query strings and sessions must never become metric labels.
    const places = await fetch(`${base}/places?q=Centro&mode=demo`, {
      headers: { 'x-nova-session': 'observability_session_123456' },
    });
    assert.equal(places.status, 200);
    const metrics = await (await fetch(`${base}/metrics`)).text();
    assert.match(metrics, /nova_http_requests_total\{method="GET",status="200"\} \d+/);
    const count = Number(metrics.match(/nova_http_request_duration_seconds_count (\d+)/)![1]);
    assert.ok(count >= 3);
    assert.match(metrics, /nova_http_request_duration_seconds_sum \d+\.\d{6}/);
    assert.match(metrics, /nova_process_uptime_seconds \d+\.\d{3}/);
    for (const privateValue of ['Centro', 'observability_session', 'req-test-12345678', 'bad id']) {
      assert.equal(metrics.includes(privateValue), false, `metrics leaked ${privateValue}`);
    }
  } finally {
    await app.close();
    for (const key of ['NOVA_DB_PATH', 'NOVA_DRIVER_DB_PATH', 'NOVA_TRIPS_DB_PATH', 'NOVA_PAYMENTS_DB_PATH', 'NOVA_SAFETY_DB_PATH', 'NOVA_ACCESS_LOG']) delete process.env[key];
  }
});
