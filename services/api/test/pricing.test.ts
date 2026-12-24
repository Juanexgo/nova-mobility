import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  computeFare,
  defaultPricing,
  driverEstimate,
  loadPricing,
  resolvePricing,
} from '../src/pricing';

test('fare breakdown sums exactly to the integer MXN total and commission comes from rules', () => {
  const fare = computeFare(defaultPricing, 'nova', 6000, 900);
  assert.equal(fare.amountMinor, Object.values(fare.breakdown).reduce((a, b) => a + b, 0));
  assert.equal(fare.commissionMinor, Math.round((fare.amountMinor * 1500) / 10000));
  assert.equal(fare.netMinor, fare.amountMinor - fare.commissionMinor);
  assert.equal(fare.breakdown.demandMinor, 0);
  assert.ok(Object.values(fare).every((value) => typeof value !== 'number' || Number.isSafeInteger(value)));
  assert.ok(Object.values(fare.breakdown).every(Number.isSafeInteger));
});

test('demand, tolls and promotions are explicit breakdown entries, never hidden', () => {
  const fare = computeFare(defaultPricing, 'comfort', 5000, 600, {
    demandBasisPoints: 2000,
    tollMinor: 3500,
    promotionMinor: 5000,
  });
  assert.ok(fare.breakdown.demandMinor > 0);
  assert.equal(fare.breakdown.tollMinor, 3500);
  assert.equal(fare.breakdown.promotionMinor, -5000);
  assert.equal(fare.amountMinor, Object.values(fare.breakdown).reduce((a, b) => a + b, 0));
  // A promotion cannot produce a zero or negative charge: the remainder must stay payable.
  assert.throws(() => computeFare(defaultPricing, 'nova', 100, 60, { promotionMinor: 100000 }));
});

test('fare engine validates rules, adjustments and route metrics', () => {
  assert.throws(() => computeFare(defaultPricing, 'nova', -1, 60));
  assert.throws(() => computeFare(defaultPricing, 'nova', 1000, Number.NaN));
  assert.throws(() => computeFare(defaultPricing, 'nova', 1000, 60, { demandBasisPoints: -1 }));
  assert.throws(() => computeFare(defaultPricing, 'nova', 1000, 60, { commissionBasisPoints: 9000 }));
  assert.throws(() => resolvePricing({ ...defaultPricing, commissionBasisPoints: 9000 }));
  assert.throws(() => resolvePricing({ ...defaultPricing, categories: { ...defaultPricing.categories, nova: { base: -1, km: 1, minute: 1 } } }));
  assert.throws(() => loadPricing('{"version":"x","taxBasisPoints":-1}'));
  const custom = resolvePricing({ ...defaultPricing, version: 'custom-rules', demandBasisPoints: 500 });
  assert.equal(custom.version, 'custom-rules');
  assert.equal(custom.demandBasisPoints, 500);
});

test('driver estimate returns integer partidas and configurable commission', () => {
  const preferences = {
    fuelKmPerLiter: 12,
    fuelPriceMinorPerLiter: 2400,
    maintenanceMinorPerKm: 100,
    fixedCostMinorPerHour: 3000,
    taxBasisPoints: 0,
    commissionBasisPoints: 1500,
  };
  const estimate = driverEstimate(preferences, 25000, 7.2, 22);
  assert.equal(estimate.commissionMinor, 3750);
  assert.equal(estimate.netMinor, 21250);
  assert.equal(estimate.fuelMinor, 1440);
  assert.equal(estimate.maintenanceMinor, 720);
  assert.equal(estimate.fixedCostMinor, 1100);
  assert.equal(estimate.operatingProfitMinor, 17990);
  assert.ok(Object.values(estimate).every(Number.isSafeInteger));
});
