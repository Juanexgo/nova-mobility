import { Body, Controller, Get, Headers, Inject, Param, Post } from '@nestjs/common';
import { PaymentService } from './payment.service';

@Controller()
export class PaymentsController {
  constructor(@Inject(PaymentService) private readonly payments: PaymentService) {}

  @Post('payments')
  create(@Headers('x-nova-session') session: string, @Body() body: Record<string, unknown>) {
    return this.payments.create(this.payments.owner(session), body);
  }

  @Get('payments')
  list(@Headers('x-nova-session') session: string) {
    return this.payments.list(this.payments.owner(session));
  }

  @Get('payments/:id')
  get(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.payments.get(this.payments.owner(session), id);
  }

  @Post('payments/:id/capture')
  capture(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.payments.capture(this.payments.owner(session), id);
  }

  @Post('payments/:id/cancel')
  cancel(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.payments.cancel(this.payments.owner(session), id);
  }

  @Post('payments/:id/refund')
  refund(@Headers('x-nova-session') session: string, @Param('id') id: string) {
    return this.payments.refund(this.payments.owner(session), id);
  }

  @Get('driver/balance')
  balance(@Headers('x-nova-session') session: string) {
    return this.payments.balance(this.payments.owner(session));
  }

  @Post('driver/payouts')
  payout(@Headers('x-nova-session') session: string, @Body() body: Record<string, unknown>) {
    return this.payments.payout(this.payments.owner(session), body);
  }

  @Get('ledger/reconciliation')
  reconciliation() {
    return this.payments.reconcile();
  }
}
