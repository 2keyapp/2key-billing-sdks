# two_key_dart_auth

Online billing-profile sign-in for 2key hosts: `BillingAuthClient` (email,
social, session, billing API token mint, portal handoff) on top of Better Auth.

Only hosts that sign users in to the billing server need this package. Hosts
that only paste and verify offline licenses depend on
[`two_key_dart_sdk`](../dart/) alone and never pull in Better Auth.

```yaml
dependencies:
  two_key_dart_sdk:
    git:
      url: https://github.com/2keyapp/2key-billing-sdks.git
      path: packages/dart
      ref: <sha>
  two_key_dart_auth:
    git:
      url: https://github.com/2keyapp/2key-billing-sdks.git
      path: packages/dart_auth
      ref: <same sha>
```

```dart
import 'package:two_key_dart_auth/two_key_dart_auth.dart';
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';

final auth = BillingAuthClient.fromConfig(config);
```

The auth value types (`BillingAuthTokens`, `BillingAuthSession`,
`BillingAuthStorage`, `SecureBillingAuthStorage`, ...) stay in
`two_key_dart_sdk`. Hosts never import `better_auth` directly.
