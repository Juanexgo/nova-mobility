/**
 * Deterministic dispatch ranking for the local sandbox.
 * No machine learning: distance (when a driver publishes a location), a
 * balancing penalty for recently assigned drivers, and a stable owner tie-break.
 */
export interface DispatchVehicle {
  category: 'nova' | 'comfort' | 'xl';
  plate: string;
  make: string;
  model: string;
  color: string;
  seats: number;
  year: number;
}

export interface DispatchDriver {
  owner: string;
  firstName: string;
  vehicle: DispatchVehicle;
  latitude?: number;
  longitude?: number;
}

export interface Origin {
  latitude: number;
  longitude: number;
}

export interface RankedDriver extends DispatchDriver {
  /** Straight-line distance from the origin, or null when the driver has not published a location. */
  distanceMeters: number | null;
  /** Rough pickup ETA at a fixed 30 km/h; explicitly an estimate, not live traffic. */
  etaSeconds: number | null;
  recentAssignments: number;
  score: number;
}

const EARTH_RADIUS_METERS = 6_371_000;
const PICKUP_SPEED_METERS_PER_SECOND = 30_000 / 3600;
/** Penalty applied per trip assigned in the last 24 h, to spread offers instead of always picking the same driver. */
const BALANCE_PENALTY_METERS = 1_500;
/** Score used when a driver has no published location: last resort, but still balanced. */
const UNKNOWN_DISTANCE_METERS = 20_000;

const radians = (degrees: number) => (degrees * Math.PI) / 180;

export function haversineMeters(a: Origin, b: Origin): number {
  const dLat = radians(b.latitude - a.latitude);
  const dLng = radians(b.longitude - a.longitude);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(radians(a.latitude)) * Math.cos(radians(b.latitude)) * Math.sin(dLng / 2) ** 2;
  return Math.round(2 * EARTH_RADIUS_METERS * Math.asin(Math.min(1, Math.sqrt(h))));
}

export function rankDrivers(
  drivers: DispatchDriver[],
  origin: Origin,
  recent: ReadonlyMap<string, number> = new Map(),
): RankedDriver[] {
  return drivers
    .map((driver) => {
      const located =
        typeof driver.latitude === 'number' && typeof driver.longitude === 'number';
      const distanceMeters = located
        ? haversineMeters(origin, { latitude: driver.latitude!, longitude: driver.longitude! })
        : null;
      const recentAssignments = recent.get(driver.owner) ?? 0;
      const score =
        (distanceMeters ?? UNKNOWN_DISTANCE_METERS) +
        recentAssignments * BALANCE_PENALTY_METERS;
      return {
        ...driver,
        distanceMeters,
        etaSeconds:
          distanceMeters === null
            ? null
            : Math.max(30, Math.round(distanceMeters / PICKUP_SPEED_METERS_PER_SECOND)),
        recentAssignments,
        score,
      };
    })
    .sort((a, b) => a.score - b.score || (a.owner < b.owner ? -1 : a.owner > b.owner ? 1 : 0));
}
