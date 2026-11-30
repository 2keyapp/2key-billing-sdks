/// Online billing-profile sign-in for 2key hosts.
///
/// [BillingAuthClient] signs in through Better Auth against the billing
/// server. It lives here, apart from `two_key_dart_sdk`, so hosts that only
/// verify offline licenses never depend on Better Auth. The auth value types
/// it uses (tokens, session, storage) stay in `two_key_dart_sdk`.
library;

export 'src/billing_auth_client.dart';
