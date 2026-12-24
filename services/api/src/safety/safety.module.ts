import { Module } from '@nestjs/common';
import { TripsModule } from '../trips/trips.module';
import { TripService } from '../trips/trip.service';
import { SafetyController } from './safety.controller';
import { SafetyService } from './safety.service';

@Module({
  imports: [TripsModule],
  controllers: [SafetyController],
  providers: [
    {
      provide: SafetyService,
      useFactory: (trips: TripService) =>
        new SafetyService({
          path: process.env.NOVA_SAFETY_DB_PATH ?? 'work/safety.sqlite',
          trips,
          adminKey: process.env.NOVA_ADMIN_KEY,
        }),
      inject: [TripService],
    },
  ],
  exports: [SafetyService],
})
export class SafetyModule {}
