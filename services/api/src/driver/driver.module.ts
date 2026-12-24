import {Body,Controller,Get,Headers,Inject,Module,Param,Post,Query} from '@nestjs/common';
import {DriverService} from './driver.service';
@Controller('driver')
export class DriverController {
 constructor(@Inject(DriverService)private readonly service:DriverService){}
 @Get() snapshot(@Headers('x-nova-session')s:string){return this.service.snapshot(this.service.owner(s));}
 @Post('profile') profile(@Headers('x-nova-session')s:string,@Body()b:unknown){return this.service.profile(this.service.owner(s),b);}
 @Post('vehicle') vehicle(@Headers('x-nova-session')s:string,@Body()b:unknown){return this.service.vehicle(this.service.owner(s),b);}
 @Post('documents/demo') documents(@Headers('x-nova-session')s:string){return this.service.documents(this.service.owner(s));}
 @Post('verification/submit') submit(@Headers('x-nova-session')s:string){return this.service.submit(this.service.owner(s));}
 @Post('verification/demo-review') review(@Headers('x-nova-session')s:string,@Body()b:unknown){return this.service.review(this.service.owner(s),b);}
 @Post('availability') availability(@Headers('x-nova-session')s:string,@Body()b:unknown){return this.service.availability(this.service.owner(s),b);}
 @Post('heartbeat') heartbeat(@Headers('x-nova-session')s:string){return this.service.heartbeat(this.service.owner(s));}
 @Post('preferences') preferences(@Headers('x-nova-session')s:string,@Body()b:unknown){return this.service.updatePreferences(this.service.owner(s),b);}
 @Get('requests') requests(@Headers('x-nova-session')s:string){return{requests:this.service.snapshot(this.service.owner(s)).requests};}
 @Post('requests/demo') request(@Headers('x-nova-session')s:string){return this.service.generateRequest(this.service.owner(s));}
 @Post('requests/:id/decision') decision(@Headers('x-nova-session')s:string,@Param('id')id:string,@Body()b:unknown){return this.service.decision(this.service.owner(s),id,b);}
 @Get('earnings') earnings(@Headers('x-nova-session')s:string,@Query('period')p:string){return this.service.earnings(this.service.owner(s),p);}
 @Post('earnings/demo') earningsDemo(@Headers('x-nova-session')s:string){return this.service.earningsDemo(this.service.owner(s));}
 @Post('earnings/reset-demo') reset(@Headers('x-nova-session')s:string){return this.service.resetEarnings(this.service.owner(s));}
}
@Module({controllers:[DriverController],providers:[{provide:DriverService,useFactory:()=>new DriverService(process.env.NOVA_DRIVER_DB_PATH??'work/driver.sqlite')}],exports:[DriverService]})
export class DriverModule{}
