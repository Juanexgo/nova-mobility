import { Body, Controller, Get, Headers, Inject, Module, Param, Post, Query, BadRequestException } from '@nestjs/common';
import { BookingService } from '../booking.service';
import { Coordinates } from '../types';
import { loadPricing } from '../pricing';

@Controller()
export class BookingController {
  constructor(@Inject(BookingService) private readonly service: BookingService) {}
  @Get('places') places(@Headers('x-nova-session') session: string, @Query('q') q: string, @Query('mode') mode: string) { this.service.owner(session); return this.service.places(q, mode); }
  @Get('routes') routes(@Headers('x-nova-session') session: string, @Query() query: Record<string, string>) {
    const c: Coordinates = { originLat: Number(query.originLat), originLng: Number(query.originLng), destinationLat: Number(query.destinationLat), destinationLng: Number(query.destinationLng) };
    if (Object.values(c).some((v) => !Number.isFinite(v)) || ['originLat', 'originLng', 'destinationLat', 'destinationLng'].some((k) => query[k] === undefined || query[k] === '')) throw new BadRequestException('Se requieren las cuatro coordenadas.');
    if (query.stops) { try { c.stops = JSON.parse(query.stops) as Coordinates['stops']; } catch { throw new BadRequestException('Paradas inválidas.'); } }
    return this.service.routes(this.service.owner(session), c, query.mode);
  }
  @Post('quotes') quote(@Headers('x-nova-session') session: string, @Body() body: Record<string, unknown>) { return this.service.quote(this.service.owner(session), body); }
  @Post('bookings') book(@Headers('x-nova-session') session: string, @Body() body: Record<string, unknown>) { return this.service.book(this.service.owner(session), body); }
  @Get('bookings') bookings(@Headers('x-nova-session') session: string) { return this.service.bookings(this.service.owner(session)); }
  @Post('bookings/:id/cancel') cancel(@Headers('x-nova-session') session: string, @Param('id') id: string) { return this.service.cancel(this.service.owner(session), id); }
}

@Module({
  controllers: [BookingController],
  providers: [
    {
      provide: BookingService,
      useFactory: () =>
        new BookingService(
          process.env.NOVA_DB_PATH ?? 'work/nova.sqlite',
          undefined,
          undefined,
          loadPricing(process.env.NOVA_PRICING_JSON),
        ),
    },
  ],
  exports: [BookingService],
})
export class BookingModule {}
