export type Mode = 'live' | 'demo';
export type Category = 'nova' | 'comfort' | 'xl';
export interface Place { id:string; name:string; address:string; latitude:number; longitude:number; source:string }
export interface Route { id:string; distanceMeters:number; durationSeconds:number; geometry:{type:'LineString';coordinates:number[][]}; source:string; synthetic:boolean }
export interface Quote { id:string; routeId:string; category:Category; currency:'MXN'; amountMinor:number; breakdown:{baseMinor:number;distanceMinor:number;timeMinor:number;taxMinor:number;demandMinor?:number;tollMinor?:number;promotionMinor?:number}; expiresAt:string; pricingVersion:string; mode:Mode; distanceMeters?:number; durationSeconds?:number; commissionBasisPoints?:number; commissionMinor?:number; netMinor?:number }
export interface Booking { id:string; status:'CONFIRMED_SANDBOX'|'CANCELLED_SANDBOX'; quote:Quote; originLabel:string;destinationLabel:string;scheduledAt:string|null;createdAt:string;mode:Mode;sandbox:true;stopLabels?:string[];route?:Route }
export interface Coordinates { originLat:number;originLng:number;destinationLat:number;destinationLng:number; stops?:Array<{latitude:number;longitude:number}> }
