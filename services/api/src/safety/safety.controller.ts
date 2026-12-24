import { Body, Controller, Get, Headers, Inject, Param, Post, Query } from '@nestjs/common';
import { SafetyService } from './safety.service';

@Controller()
export class SafetyController {
  constructor(@Inject(SafetyService) private readonly safety: SafetyService) {}

  @Post('safety/incidents')
  report(@Headers('x-nova-session') session: string, @Body() body: Record<string, unknown>) {
    return this.safety.report(this.safety.owner(session), body);
  }

  @Get('safety/incidents')
  incidents(@Headers('x-nova-session') session: string) {
    return this.safety.incidents(this.safety.owner(session));
  }

  @Get('safety/incidents/:id')
  incident(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.safety.incident(this.safety.owner(session), id);
  }

  @Post('support/tickets')
  createTicket(@Headers('x-nova-session') session: string, @Body() body: Record<string, unknown>) {
    return this.safety.createTicket(this.safety.owner(session), body);
  }

  @Get('support/tickets')
  tickets(@Headers('x-nova-session') session: string) {
    return this.safety.tickets(this.safety.owner(session));
  }

  @Get('support/tickets/:id')
  ticket(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.safety.ticket(this.safety.owner(session), id);
  }

  @Post('support/tickets/:id/messages')
  message(
    @Headers('x-nova-session') session: string,
    @Param('id') id: string,
    @Body() body: Record<string, unknown>,
  ) {
    return this.safety.addMessage(this.safety.owner(session), id, body);
  }

  @Get('admin/incidents')
  adminIncidents(@Headers('x-nova-admin') key: string) {
    return this.safety.adminIncidents(key);
  }

  @Post('admin/incidents/:id/status')
  adminIncidentStatus(
    @Headers('x-nova-admin') key: string,
    @Param('id') id: string,
    @Body() body: Record<string, unknown>,
  ) {
    return this.safety.adminIncidentStatus(key, id, body);
  }

  @Get('admin/tickets')
  adminTickets(@Headers('x-nova-admin') key: string) {
    return this.safety.adminTickets(key);
  }

  @Post('admin/tickets/:id/reply')
  adminReply(
    @Headers('x-nova-admin') key: string,
    @Param('id') id: string,
    @Body() body: Record<string, unknown>,
  ) {
    return this.safety.adminReply(key, id, body);
  }

  @Post('admin/tickets/:id/close')
  adminClose(@Headers('x-nova-admin') key: string, @Param('id') id: string) {
    return this.safety.adminClose(key, id);
  }

  @Get('admin/audit')
  adminAudit(@Headers('x-nova-admin') key: string, @Query('limit') _limit: string) {
    return this.safety.adminAudit(key);
  }

}
