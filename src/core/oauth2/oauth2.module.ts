import { Global, Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { OAuth2InternalService } from './oauth2-internal.service';
import { OAuth2Controller } from './oauth2.controller';
import { ClientCredentialsGuard } from './guards/client-credentials.guard';

@Global()
@Module({
  imports: [JwtModule.register({})],
  controllers: [OAuth2Controller],
  providers: [OAuth2InternalService, ClientCredentialsGuard],
  exports: [OAuth2InternalService, ClientCredentialsGuard],
})
export class OAuth2Module {}
