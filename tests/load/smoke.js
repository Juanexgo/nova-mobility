// k6 smoke/load profile for the local NOVA API.
// NOT executed in this workspace (k6 is not installed); see docs/PHASE9_PRODUCTION.md.
// Run against the loopback sandbox only:
//   k6 run tests/load/smoke.js
import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  vus: 5,
  duration: '20s',
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
  },
};

const BASE = __ENV.API_BASE_URL || 'http://127.0.0.1:8788';

export default function () {
  const health = http.get(`${BASE}/health`);
  check(health, { 'health 200': (r) => r.status === 200 });
  const metrics = http.get(`${BASE}/metrics`);
  check(metrics, {
    'metrics 200': (r) => r.status === 200,
    'metrics are text': (r) => String(r.headers['Content-Type']).includes('text/plain'),
  });
  const unauthorized = http.get(`${BASE}/bookings`);
  check(unauthorized, { 'bookings require a session': (r) => r.status === 401 });
  sleep(1);
}
