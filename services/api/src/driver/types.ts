export type VerificationStatus='DRAFT'|'SUBMITTED'|'DEMO_APPROVED'|'DEMO_REJECTED';
export interface DriverProfile {firstName:string;lastName:string;phone:string;city:'merida'}
export interface DriverVehicle {make:string;model:string;year:number;plate:string;color:string;seats:number;category:'nova'|'comfort'|'xl'}
export interface DriverDocument {id:string;kind:'license'|'insurance'|'registration';name:string;expiresAt:string;synthetic:true;status:'DEMO_SAMPLE'}
export interface DriverPreferences {fuelKmPerLiter:number;fuelPriceMinorPerLiter:number;maintenanceMinorPerKm:number;fixedCostMinorPerHour:number;commissionBasisPoints:number;taxBasisPoints:number;goalMinorDaily:number}
export interface CostEstimate {commissionMinor:number;netMinor:number;fuelMinor:number;maintenanceMinor:number;fixedCostMinor:number;taxMinor:number;operatingProfitMinor:number;profitPerKmMinor:number;profitPerHourMinor:number}
export interface DriverRequest {id:string;status:'PENDING'|'ACCEPTED_DEMO'|'REJECTED_DEMO'|'EXPIRED';createdAt:string;expiresAt:string;category:'nova'|'comfort'|'xl';currency:'MXN';offeredMinor:number;pickupDistanceMeters:number;pickupDurationSeconds:number;pickupLabel:string;destinationLabel:string;tripDistanceMeters:number;tripDurationSeconds:number;costEstimate:CostEstimate;synthetic:true}
export interface EarningRecord {id:string;occurredAt:string;grossMinor:number;passengerKm:number;emptyKm:number;onlineMinutes:number;effectiveMinutes:number;synthetic:true;tripId?:string}
export interface DriverEarnings extends CostEstimate {period:'day'|'week'|'month';currency:'MXN';synthetic:boolean;tripCount:number;grossMinor:number;passengerKm:number;emptyKm:number;onlineMinutes:number;effectiveMinutes:number;records:EarningRecord[]}
export interface DriverState {profile:DriverProfile|null;vehicle:DriverVehicle|null;documents:DriverDocument[];verification:{status:VerificationStatus;reason:string|null};availability:{online:boolean;expiresAt:string|null};preferences:DriverPreferences}
export interface DriverSnapshot extends DriverState {sandbox:true;eligibility:{eligible:boolean;reasons:string[]};requests:DriverRequest[];earnings:DriverEarnings}
