import { Controller, Get, Headers, Inject } from '@nestjs/common';
import { DriverService } from '../driver/driver.service';
import { PaymentService } from '../payments/payment.service';
import { SafetyService } from '../safety/safety.service';
import { TripService } from '../trips/trip.service';

/**
 * Read-only administration surface for the local console. Every route is
 * gated by the single local admin key; no production RBAC is implied.
 */
@Controller('admin')
export class AdminController {
  constructor(
    @Inject(SafetyService) private readonly safety: SafetyService,
    @Inject(DriverService) private readonly driver: DriverService,
    @Inject(PaymentService) private readonly payments: PaymentService,
    @Inject(TripService) private readonly trips: TripService,
  ) {}

  @Get('overview')
  overview(@Headers('x-nova-admin') key: string) {
    const safety = this.safety.adminOverview(key);
    return {
      ...safety,
      drivers: this.driver.adminSummary(),
      payments: this.payments.adminSummary(),
      trips: this.trips.adminSummary(),
    };
  }

  @Get('drivers')
  drivers(@Headers('x-nova-admin') key: string) {
    this.safety.adminAuthorize(key);
    return { drivers: this.driver.adminList() };
  }

  @Get('payments')
  paymentList(@Headers('x-nova-admin') key: string) {
    this.safety.adminAuthorize(key);
    return {
      payments: this.payments.adminList(),
      reconciliation: this.payments.reconcile(),
    };
  }

  @Get('trips')
  tripList(@Headers('x-nova-admin') key: string) {
    this.safety.adminAuthorize(key);
    return { trips: this.trips.adminList() };
  }
}
