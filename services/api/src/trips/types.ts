import type { Category } from '../types';

export type TripStatus =
  | 'REQUESTED'
  | 'SEARCHING_DRIVER'
  | 'DRIVER_ASSIGNED'
  | 'DRIVER_EN_ROUTE'
  | 'DRIVER_ARRIVED'
  | 'PASSENGER_VERIFIED'
  | 'IN_PROGRESS'
  | 'COMPLETED'
  | 'CANCELLED'
  | 'EXPIRED'
  | 'FAILED';

export type OfferStatus = 'PENDING' | 'ACCEPTED' | 'REJECTED' | 'EXPIRED' | 'SUPERSEDED';

export interface TripFare {
  amountMinor: number;
  breakdown: Record<string, number>;
  pricingVersion: string;
  commissionBasisPoints: number;
  commissionMinor: number;
  netMinor: number;
}

export interface TripDriverPublic {
  firstName: string;
  vehicle: {
    make: string;
    model: string;
    year: number;
    plate: string;
    color: string;
    seats: number;
    category: Category;
  };
}

export interface TripPayload {
  category: Category;
  originLabel: string;
  destinationLabel: string;
  stops: string[];
  route: { distanceMeters: number; durationSeconds: number; coordinates: number[][] };
  fare: TripFare;
  driver: TripDriverPublic | null;
  pinAttempts: number;
}

export interface TripEventView {
  at: string;
  status: TripStatus;
  actor: 'rider' | 'driver' | 'system';
}

export interface TripView {
  id: string;
  role: 'rider' | 'driver';
  status: TripStatus;
  category: Category;
  currency: 'MXN';
  originLabel: string;
  destinationLabel: string;
  stops: string[];
  route: { distanceMeters: number; durationSeconds: number; coordinates?: number[][] };
  fare: {
    amountMinor: number;
    breakdown?: Record<string, number>;
    pricingVersion: string;
    commissionMinor?: number;
    netMinor?: number;
  };
  /** Only the rider receives the pickup PIN; the driver must ask for it in person. */
  pin?: string;
  driver: TripDriverPublic | null;
  createdAt: string;
  updatedAt: string;
  events: TripEventView[];
}

export interface DriverEstimateView {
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

export interface DriverTripOffer {
  offerId: string;
  expiresAt: string;
  attempt: number;
  trip: {
    id: string;
    category: Category;
    originLabel: string;
    destinationLabel: string;
    distanceMeters: number;
    durationSeconds: number;
    fareMinor: number;
    pickupDistanceMeters: number | null;
    pickupEtaSeconds: number | null;
    estimate: DriverEstimateView;
  };
}

export interface DriverTripsView {
  offers: DriverTripOffer[];
  activeTrip: TripView | null;
}
