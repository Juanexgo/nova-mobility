import { Module } from '@nestjs/common';
import { DriverModule } from '../driver/driver.module';
import { PaymentsModule } from '../payments/payments.module';
import { SafetyModule } from '../safety/safety.module';
import { TripsModule } from '../trips/trips.module';
import { AdminController } from './admin.controller';

@Module({
  imports: [SafetyModule, DriverModule, PaymentsModule, TripsModule],
  controllers: [AdminController],
})
export class AdminModule {}
