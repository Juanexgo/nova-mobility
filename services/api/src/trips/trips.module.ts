import { Module } from '@nestjs/common';
import { BookingModule } from '../booking/booking.module';
import { BookingService } from '../booking.service';
import { DriverModule } from '../driver/driver.module';
import { DriverService } from '../driver/driver.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';
import { RealtimeHub } from '../realtime/realtime.hub';
import { TripService } from './trip.service';
import { TripsController } from './trips.controller';

@Module({
  imports: [BookingModule, DriverModule],
  controllers: [TripsController],
  providers: [
    { provide: RealtimeHub, useFactory: () => new RealtimeHub() },
    {
      provide: TripService,
      useFactory: (hub: RealtimeHub, booking: BookingService, driver: DriverService) =>
        new TripService({
          path: process.env.NOVA_TRIPS_DB_PATH ?? 'work/trips.sqlite',
          hub,
          booking,
          driver,
        }),
      inject: [RealtimeHub, BookingService, DriverService],
    },
    {
      provide: RealtimeGateway,
      useFactory: (hub: RealtimeHub, trips: TripService) => new RealtimeGateway(hub, trips),
      inject: [RealtimeHub, TripService],
    },
  ],
  exports: [TripService, RealtimeGateway, RealtimeHub],
})
export class TripsModule {}
