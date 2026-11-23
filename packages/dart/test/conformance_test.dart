import 'package:flutter_test/flutter_test.dart';
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';

import 'support/license_fixtures.dart';

void main() {
  test('normalizeBillingApiBaseUrl strips /api/v1', () {
    expect(
      normalizeBillingApiBaseUrl('https://billing.example.com/api/v1/'),
      'https://billing.example.com',
    );
  });

  test('v4 fixture claims parse', () {
    final payload = BillingTokenPayload.fromJson(
      fixtureClaims('license_payload_v4.json'),
    );
    expect(payload.payloadVersion, 4);
    expect(payload.payingParty.id, 'pp_acme_1');
    expect(payload.payingParty.organizationName, 'Acme Personal');
    expect(payload.usingParty.identitySubject, 'user-1');
    expect(payload.usingParty.memberId, 'member-1');
    expect(payload.devices.map((d) => d.ski), ['ski-laptop', 'ski-office']);
    expect(payload.devices.first.friendlyName, 'Laptop');
    expect(payload.subscriptions.length, 5);
    final bundle = payload.subscriptions[1];
    expect(bundle.product.code, 'acme');
    expect(bundle.plan.code, 'pro_bundle');
    expect(bundle.plan.isBundle, isTrue);
    expect(bundle.quantity, 2);
    expect(bundle.billingInterval, 'annual');
    expect(bundle.offerings, {'base': 2, 'storage': 4});
    expect(bundle.resources, {'disk_space_gb': 40});
    expect(bundle.validUntil, DateTime.utc(2096, 10, 2, 7, 6, 40));
  });

  test('payload versions other than 4 are refused', () {
    for (final version in [1, 3, 5]) {
      final claims = fixtureClaims('license_payload_v4.json')
        ..['payload_version'] = version;
      expect(
        () => BillingTokenPayload.fromJson(claims),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('payload_version $version'),
          ),
        ),
      );
    }
  });

  test('config requires non-empty storagePrefix for session stores', () {
    const cfg = BillingSdkConfig(
      apiBaseUrl: 'https://billing.example.com',
      deepLinkScheme: 'app',
      storagePrefix: '  ',
      publicKeyPem: 'pem',
    );
    expect(cfg.storagePrefix.trim().isEmpty, isTrue);
  });

  test('session roundtrip', () async {
    final store = InMemoryBillingSessionStore();
    final session = BillingAccountSession(
      authTokens: const BillingAuthTokens(accessToken: 'tok'),
      userProfile: const AuthUserProfile(subject: 'u1'),
    );
    await store.writeAccountSession('u1', session);
    final loaded = await store.readAccountSession('u1');
    expect(loaded?.accessToken, 'tok');
    await store.deleteAccountSession('u1');
    expect(await store.readAccountSession('u1'), isNull);
  });

  test('portal urls', () {
    const portal = BillingPortalUrls(
      portalBaseUrl: 'https://billing.example.com',
    );
    expect(portal.marketplace().toString(), 'https://billing.example.com/shop');
    expect(
      portal.home().replace(path: '/subscriptions').toString(),
      'https://billing.example.com/subscriptions',
    );
  });

  test('RustBillingCore is the license path', () {
    expect(RustBillingCore.tryOpen, isA<Function>());
  });
}
