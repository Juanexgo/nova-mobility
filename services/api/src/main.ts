import { createApp } from './app';
import { RealtimeGateway } from './realtime/realtime.gateway';
async function main(){const app=await createApp();await app.listen(Number(process.env.NOVA_API_PORT??8788),'127.0.0.1');const gateway=app.get(RealtimeGateway);gateway.attach(app.getHttpServer());console.log('NOVA local sandbox API ready on loopback. Sandbox dispatch only; no real dispatch or payments.');}
main().catch(()=>{console.error('NOVA API could not start. Check port, Node24 and local configuration.');process.exitCode=1;});
