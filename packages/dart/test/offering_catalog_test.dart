import 'package:flutter_test/flutter_test.dart';
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';

import 'support/license_fixtures.dart';

void main() {
  final catalog = OfferingCatalog.parse(
    readFixtureText('acme_catalog_export.json'),
  );

  group('OfferingCatalog (catalog export v1)', () {
    test('reads plans with flags, units and prices', () {
      final bundle = catalog.plans['pro_bundle']!;
      expect(bundle.productCode, 'acme');
      expect(bundle.displayName, 'Pro Bundle');
      expect(bundle.isBundle, isTrue);
      expect(bundle.isBase, isTrue);
      expect(bundle.isAddOn, isFalse);
      expect(bundle.offerings, {'base': 1, 'storage': 2});
      expect(bundle.pricings['annual']!.basePrice, 25);
      expect(bundle.pricings['annual']!.currency, 'USD');
      expect(bundle.trialDays, 14);
      expect(catalog.plans['storage']!.isAddOn, isTrue);
      expect(catalog.plans['legacy_base']!.isActive, isFalse);
      expect(catalog.plans['office_sign']!.comingSoon, isTrue);
      expect(catalog.plans['base']!.comingSoon, isFalse);
    });

    test('reads offerings, settings and resources', () {
      final storage = catalog.offerings['storage']!;
      expect(storage.resources, {'disk_space_gb': 10});
      expect(storage.surfaces, ['mail']);
      expect(catalog.requiredOfferings('storage'), ['base']);
      expect(catalog.requiredOfferings('base'), isEmpty);
      expect(catalog.offerings['base']!.settings['maxDevices'], 3);
      expect(catalog.offerings['office_sign']!.settings['package'], 'personal');
      expect(catalog.satisfiedBy('base'), ['legacy_base']);
      expect(catalog.resources['disk_space_gb']!.unit, 'GB');
      expect(catalog.knowsOffering('storage'), isTrue);
      expect(catalog.knowsPlan('pro_bundle'), isTrue);
      expect(catalog.knowsResource('disk_space_gb'), isTrue);
      expect(catalog.knowsOffering('beta_tools'), isFalse);
      expect(catalog.hosts['desktop']!.licensedPlatforms, ['desktop']);
      expect(catalog.hosts['office']!.licensesPlatform('linux'), isTrue);
    });

    test('forHost keeps the offerings the host sells', () {
      final web = catalog.forHost('web');
      expect(web.hostKey, 'web');
      expect(web.offerings.keys.toSet(), {'base', 'storage'});
      expect(web.plans.keys.toSet(), {'base', 'pro_bundle', 'storage'});
      expect(web.satisfiedBy('base'), isEmpty);
      expect(web.knowsResource('disk_space_gb'), isTrue);

      final desktop = catalog.forHost('desktop');
      expect(desktop.offerings.keys.toSet(), {
        'base',
        'storage',
        'legacy_base',
      });

      final office = catalog.forHost('office');
      expect(office.offerings.keys, ['office_sign']);
      expect(office.knowsResource('disk_space_gb'), isFalse);
      expect(() => catalog.forHost('nope'), throwsArgumentError);
    });

    test('rejects another export version', () {
      expect(
        () => OfferingCatalog.fromJson({'exportVersion': 2, 'products': {}}),
        throwsFormatException,
      );
    });
  });
}
