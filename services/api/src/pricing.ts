import type { Category } from './types';

export interface CategoryRates { base: number; km: number; minute: number }
export interface PricingRules {
  version: string;
  taxBasisPoints: number;
  /** Platform take-rate used for driver estimates and trip completion. Configurable, never assumed viable. */
  commissionBasisPoints?: number;
  /** Simulated demand adjustment, in basis points of base+distance+time. Zero by default: no real demand data is claimed. */
  demandBasisPoints?: number;
  tollMinor?: number;
  promotionMinor?: number;
  categories: Record<Category, CategoryRates>;
}
export interface ResolvedPricingRules extends PricingRules {
  commissionBasisPoints: number;
  demandBasisPoints: number;
  tollMinor: number;
  promotionMinor: number;
}
export interface FareAdjustments {
  demandBasisPoints?: number;
  tollMinor?: number;
  promotionMinor?: number;
  commissionBasisPoints?: number;
}
export interface FareBreakdown {
  baseMinor: number;
  distanceMinor: number;
  timeMinor: number;
  demandMinor: number;
  tollMinor: number;
  /** Negative or zero. Kept in the breakdown so every entry still sums to amountMinor. */
  promotionMinor: number;
  taxMinor: number;
}
export interface FareResult {
  amountMinor: number;
  breakdown: FareBreakdown;
  pricingVersion: string;
  commissionBasisPoints: number;
  commissionMinor: number;
  netMinor: number;
}
export interface CostPreferences {
  fuelKmPerLiter: number;
  fuelPriceMinorPerLiter: number;
  maintenanceMinorPerKm: number;
  fixedCostMinorPerHour: number;
  taxBasisPoints: number;
  commissionBasisPoints: number;
}
export interface DriverCostEstimate {
  commissionMinor: number;
  netMinor: number;
  fuelMinor: number;
  maintenanceMinor: number;
  fixedCostMinor: number;
  taxMinor: number;
  operatingProfitMinor: number;
  profitPerKmMinor: number;
  profitPerHourMinor: number;
}

const CATEGORIES: readonly Category[] = ['nova', 'comfort', 'xl'];
const integer = (value: unknown, min: number, max: number) =>
  typeof value === 'number' && Number.isSafeInteger(value) && value >= min && value <= max;

export const defaultPricing: ResolvedPricingRules = {
  version: 'merida-local-sandbox-v1',
  taxBasisPoints: 1600,
  commissionBasisPoints: 1500,
  demandBasisPoints: 0,
  tollMinor: 0,
  promotionMinor: 0,
  categories: {
    nova: { base: 2500, km: 950, minute: 180 },
    comfort: { base: 3500, km: 1250, minute: 220 },
    xl: { base: 4500, km: 1600, minute: 280 },
  },
};

/** Validates every rule and fills optional phase-4 fields with explicit, conservative defaults. */
export function resolvePricing(rules: PricingRules): ResolvedPricingRules {
  if (!rules || typeof rules !== 'object') throw new Error('Invalid local pricing rules');
  if (typeof rules.version !== 'string' || !rules.version || rules.version.length > 80) throw new Error('Invalid local pricing rules');
  if (!integer(rules.taxBasisPoints, 0, 10000)) throw new Error('Invalid local pricing rules');
  const commission = rules.commissionBasisPoints ?? defaultPricing.commissionBasisPoints;
  const demand = rules.demandBasisPoints ?? 0;
  const toll = rules.tollMinor ?? 0;
  const promotion = rules.promotionMinor ?? 0;
  if (!integer(commission, 0, 5000) || !integer(demand, 0, 10000) || !integer(toll, 0, 100000) || !integer(promotion, 0, 100000)) throw new Error('Invalid local pricing rules');
  const categories = {} as Record<Category, CategoryRates>;
  for (const category of CATEGORIES) {
    const rates = rules.categories?.[category];
    const resolved = {} as CategoryRates;
    for (const key of ['base', 'km', 'minute'] as const) {
      const value = rates?.[key];
      if (!integer(value, 0, 1_000_000)) throw new Error('Invalid local pricing rate');
      resolved[key] = value;
    }
    categories[category] = resolved;
  }
  return { version: rules.version, taxBasisPoints: rules.taxBasisPoints, commissionBasisPoints: commission, demandBasisPoints: demand, tollMinor: toll, promotionMinor: promotion, categories };
}

export function loadPricing(raw?: string): ResolvedPricingRules {
  if (!raw) return defaultPricing;
  return resolvePricing(JSON.parse(raw) as PricingRules);
}

/**
 * Single pricing engine for quotes and trips. Every partida is rounded to integer MXN minor units
 * and the breakdown entries sum exactly to amountMinor. Client-supplied amounts are never read.
 */
export function computeFare(rules: ResolvedPricingRules, category: Category, distanceMeters: number, durationSeconds: number, adjustments: FareAdjustments = {}): FareResult {
  const rates = rules.categories[category];
  if (!rates) throw new Error('Categoría no disponible para esta prueba.');
  if (!Number.isFinite(distanceMeters) || distanceMeters < 0 || !Number.isFinite(durationSeconds) || durationSeconds < 0) throw new Error('Métricas de ruta inválidas.');
  const demandBps = adjustments.demandBasisPoints ?? rules.demandBasisPoints;
  const tollMinor = adjustments.tollMinor ?? rules.tollMinor;
  const promotionRequested = adjustments.promotionMinor ?? rules.promotionMinor;
  const commissionBps = adjustments.commissionBasisPoints ?? rules.commissionBasisPoints;
  if (!integer(demandBps, 0, 10000) || !integer(tollMinor, 0, 100000) || !integer(promotionRequested, 0, 100000) || !integer(commissionBps, 0, 5000)) throw new Error('Ajuste de tarifa inválido.');
  const baseMinor = rates.base;
  const distanceMinor = Math.round(distanceMeters * rates.km / 1000);
  const timeMinor = Math.round(durationSeconds * rates.minute / 60);
  const demandMinor = Math.round((baseMinor + distanceMinor + timeMinor) * demandBps / 10000);
  const promotionMinor = -Math.min(promotionRequested, baseMinor + distanceMinor + timeMinor + demandMinor + tollMinor);
  const taxable = baseMinor + distanceMinor + timeMinor + demandMinor + tollMinor + promotionMinor;
  const taxMinor = Math.round(taxable * rules.taxBasisPoints / 10000);
  const amountMinor = taxable + taxMinor;
  const commissionMinor = Math.round(amountMinor * commissionBps / 10000);
  const netMinor = amountMinor - commissionMinor;
  const breakdown: FareBreakdown = { baseMinor, distanceMinor, timeMinor, demandMinor, tollMinor, promotionMinor, taxMinor };
  if (![amountMinor, commissionMinor, netMinor, ...Object.values(breakdown)].every(Number.isSafeInteger) || amountMinor <= 0) throw new Error('Cotización fuera del rango monetario permitido.');
  return { amountMinor, breakdown, pricingVersion: rules.version, commissionBasisPoints: commissionBps, commissionMinor, netMinor };
}

/** Driver-side operating estimate. Commission may be overridden by platform rules for dispatch/trips. */
export function driverEstimate(prefs: CostPreferences, grossMinor: number, kilometers: number, minutes: number, commissionBasisPoints = prefs.commissionBasisPoints): DriverCostEstimate {
  const commissionMinor = Math.round(grossMinor * commissionBasisPoints / 10000);
  const netMinor = grossMinor - commissionMinor;
  const fuelMinor = Math.round(kilometers / prefs.fuelKmPerLiter * prefs.fuelPriceMinorPerLiter);
  const maintenanceMinor = Math.round(kilometers * prefs.maintenanceMinorPerKm);
  const fixedCostMinor = Math.round(minutes / 60 * prefs.fixedCostMinorPerHour);
  const taxMinor = Math.round(grossMinor * prefs.taxBasisPoints / 10000);
  const operatingProfitMinor = netMinor - fuelMinor - maintenanceMinor - fixedCostMinor - taxMinor;
  return {
    commissionMinor,
    netMinor,
    fuelMinor,
    maintenanceMinor,
    fixedCostMinor,
    taxMinor,
    operatingProfitMinor,
    profitPerKmMinor: kilometers ? Math.round(operatingProfitMinor / kilometers) : 0,
    profitPerHourMinor: minutes ? Math.round(operatingProfitMinor * 60 / minutes) : 0,
  };
}
