import 'package:flutter_test/flutter_test.dart';
import 'package:two_key_dart_sdk/billing_dart_sdk.dart';

import 'support/license_fixtures.dart';

BillingTokenPayload _license(
  String payingParty,
  List<Map<String, dynamic>> subscriptions, {
  List<String> skis = const [],
}) => BillingTokenPayload.fromJson(
  licenseClaims(
    payingPartyId: payingParty,
    subscriptions: subscriptions,
    devices: [
      for (final ski in skis) {'ski': ski, 'device_id': 'dev-$ski'},
    ],
  ),
);

void main() {
  group('device licenses, one per organization', () {
    test('merge joins seats, keeps the first payer, drops repeats', () {
      final shared = subscriptionClaim(
        id: 's-shared',
        payingPartyId: '4',
        planCode: 'pro_bundle',
        isBundle: true,
        quantity: 2,
        offerings: {'base': 2, 'storage': 4},
        resources: {'disk_space_gb': 40},
      );
      final merged = BillingTokenPayload.merge([
        _license(
          '4',
          [subscriptionClaim(id: 's-base', payingPartyId: '4'), shared],
          skis: ['a', 'b'],
        ),
        _license(
          '15',
          [shared, subscriptionClaim(id: 's-org', payingPartyId: '15')],
          skis: ['b', 'c'],
        ),
      ]);
      expect(merged.payingParty.id, '4');
      expect(merged.subscriptionIds, ['s-base', 's-shared', 's-org']);
      expect(merged.devices.map((d) => d.ski), ['a', 'b', 'c']);
      expect(
        merged.organizationPaidSubscriptions.map((s) => s.subscriptionId),
        ['s-org'],
      );
      final p = merged.processor(clock: () => DateTime.utc(2030));
      expect(p.offerings(), {'base': 4, 'storage': 4});
      expect(p.resources(), {'disk_space_gb': 40});
    });

    test('merge of one license is that license', () {
      final only = _license('4', [subscriptionClaim(id: 's')]);
      expect(BillingTokenPayload.merge([only]), same(only));
    });

    test('splitLicenses takes one license per line', () {
      expect(BillingSdk.splitLicenses(' a.b.c\r\n\nd.e.f \n'), [
        'a.b.c',
        'd.e.f',
      ]);
    });

    test('device matching uses the license devices', () {
      final license = _license('4', [subscriptionClaim(id: 's')], skis: ['a']);
      expect(license.listsSki('a'), isTrue);
      expect(license.listsSki('z'), isFalse);
      expect(license.allowsDevice('z'), isFalse);
      expect(_license('4', []).allowsDevice('z'), isTrue);
    });
  });
}
