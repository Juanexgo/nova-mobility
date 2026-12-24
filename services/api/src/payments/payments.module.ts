import { Module } from '@nestjs/common';
import { TripsModule } from '../trips/trips.module';
import { TripService } from '../trips/trip.service';
import { PaymentService } from './payment.service';
import { PaymentsController } from './payments.controller';

@Module({
  imports: [TripsModule],
  controllers: [PaymentsController],
  providers: [
    {
      provide: PaymentService,
      useFactory: (trips: TripService) =>
        new PaymentService({
          path: process.env.NOVA_PAYMENTS_DB_PATH ?? 'work/payments.sqlite',
          trips,
        }),
      inject: [TripService],
    },
  ],
  exports: [PaymentService],
})
export class PaymentsModule {}
