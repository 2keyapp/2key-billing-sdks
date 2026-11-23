import 'package:flutter_test/flutter_test.dart';
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';

import 'support/license_fixtures.dart';

DateTime _unix(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

BillingTokenPayload _caseLicense(Map<String, dynamic> spec) {
  final claims = fixtureClaims(spec['file'] as String);
  final only = (spec['subscriptions'] as List?)?.cast<String>();
  if (only != null) {
    claims['subscriptions'] = [
      for (final s in claims['subscriptions'] as List)
        if (only.contains((s as Map)['subscription_id'])) s,
    ];
  }
  return BillingTokenPayload.fromJson(claims);
}

void main() {
  final expectedDoc = readFixture('license_v4_expected.json');
  final now = _unix(expectedDoc['now'] as int);
  final catalog = OfferingCatalog.parse(
    readFixtureText(expectedDoc['catalogFile'] as String),
  );

  group('license v4 conformance (license_v4_expected.json)', () {
    for (final raw in expectedDoc['cases'] as List) {
      final c = raw as Map<String, dynamic>;
      test(c['name'], () {
        final payload = BillingTokenPayload.merge([
          for (final l in c['licenses'] as List)
            _caseLicense(l as Map<String, dynamic>),
        ]);
        final catalogSpec = c['catalog'] as Map<String, dynamic>?;
        final host = catalogSpec?['host'] as String?;
        final processor = payload.processor(
          catalog: catalogSpec == null
              ? null
              : host == null
              ? catalog
              : catalog.forHost(host),
          clock: () => now,
        );
        final e = c['expected'] as Map<String, dynamic>;

        expect(processor.plans(), e['plans']);
        expect(processor.offerings(), e['offerings']);
        expect(processor.resources(), e['resources']);
        (e['offeringCount'] as Map).forEach((code, n) {
          expect(
            processor.offeringCount(code),
            n,
            reason: 'offeringCount $code',
          );
        });
        (e['resourceAmount'] as Map).forEach((key, n) {
          expect(
            processor.resourceAmount(key),
            n,
            reason: 'resourceAmount $key',
          );
        });
        (e['holdsPlan'] as Map).forEach((code, v) {
          expect(processor.holdsPlan(code), v, reason: 'holdsPlan $code');
        });
        (e['holds'] as Map).forEach((code, v) {
          expect(processor.holds(code), v, reason: 'holds $code');
        });
        (e['sources'] as Map).forEach((code, ids) {
          expect(
            processor.sources(code).map((s) => s.subscriptionId).toList(),
            ids,
            reason: 'sources $code',
          );
        });
        (e['expiry'] as Map).forEach((code, unix) {
          expect(
            processor.expiryFor(code),
            unix == null ? isNull : _unix(unix as int),
            reason: 'expiryFor $code',
          );
        });
        expect(
          payload.allSubscriptionsEnded(now: now),
          e['allSubscriptionsEnded'],
        );
        if (e['subscriptionIds'] != null) {
          expect(payload.subscriptionIds, e['subscriptionIds']);
        }
        if (e['deviceSkis'] != null) {
          expect(payload.devices.map((d) => d.ski).toList(), e['deviceSkis']);
        }
        if (e['payingPartyId'] != null) {
          expect(payload.payingParty.id, e['payingPartyId']);
        }
      });
    }
  });

  group('LicenseProcessor', () {
    final payload = BillingTokenPayload.fromJson(
      fixtureClaims('license_payload_v4.json'),
    );

    test('sources expose plan code and bundle flag', () {
      final sources = payload.processor(clock: () => now).sources('storage');
      expect(sources.single.plan.code, 'pro_bundle');
      expect(sources.single.plan.isBundle, isTrue);
      final base = payload.processor(clock: () => now).sources('base');
      expect(base.first.plan.isBundle, isFalse);
    });

    test('follows the clock: a subscription drops out when it ends', () {
      var at = now;
      final processor = payload.processor(clock: () => at);
      expect(processor.offeringCount('storage'), 4);
      at = _unix(4000000000);
      expect(processor.offeringCount('storage'), 0);
      expect(processor.offeringCount('base'), 3);
    });

    test('a status other than active or trialing is not counted', () {
      final p = BillingTokenPayload.fromJson(
        licenseClaims(
          subscriptions: [
            subscriptionClaim(id: 's1', status: 'canceled', quantity: 2),
            subscriptionClaim(id: 's2', status: 'trialing'),
          ],
        ),
      ).processor(clock: () => now);
      expect(p.plans(), {'base': 1});
    });

    test('BillingSdk.licenseProcessor is null without a license', () {
      BillingSdk.resetForTesting();
      expect(BillingSdk.licenseProcessor(), isNull);
    });
  });
}
