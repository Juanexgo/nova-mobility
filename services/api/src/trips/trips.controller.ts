import { Body, Controller, Get, Headers, Inject, Param, Post } from '@nestjs/common';
import { TripService } from './trip.service';

@Controller('trips')
export class TripsController {
  constructor(@Inject(TripService) private readonly trips: TripService) {}

  @Post()
  create(@Headers('x-nova-session') session: string, @Body() body: Record<string, unknown>) {
    return this.trips.request(this.trips.owner(session), body);
  }

  @Get()
  list(@Headers('x-nova-session') session: string) {
    return this.trips.list(this.trips.owner(session));
  }

  @Get('driver')
  driver(@Headers('x-nova-session') session: string) {
    return this.trips.driverView(this.trips.owner(session));
  }

  @Get(':id')
  get(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.trips.get(this.trips.owner(session), id);
  }

  @Post(':id/driver-decision')
  decision(
    @Headers('x-nova-session') session: string,
    @Param('id') id: string,
    @Body() body: Record<string, unknown>,
  ) {
    return this.trips.driverDecision(this.trips.owner(session), id, body);
  }

  @Post(':id/driver-state')
  driverState(
    @Headers('x-nova-session') session: string,
    @Param('id') id: string,
    @Body() body: Record<string, unknown>,
  ) {
    return this.trips.driverAction(this.trips.owner(session), id, body);
  }

  @Post(':id/cancel')
  cancel(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.trips.cancel(this.trips.owner(session), id);
  }
}
