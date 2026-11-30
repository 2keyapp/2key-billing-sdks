import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';

Map<String, dynamic> _plan(String interval) => {
      'id': '42',
      'code': 'basic_bundle',
      'productId': '7',
      'productCode': 'acme',
      'productName': 'Acme',
      'name': 'Basic Bundle',
      'trialDays': 14,
      'billingInterval': interval,
      'basePrice': 9.5,
      'currency': 'USD',
      'comingSoon': false,
      'offerings': [
        {
          'planId': '42',
          'offeringId': '3',
          'offeringCode': 'seat',
          'displayName': 'Seat',
          'productId': '7',
          'productCode': 'acme',
          'unitsPerPlan': 2,
          'settings': {'maxDevices': 3},
          'resources': {'storage_gb': 10},
          'isActive': true,
        },
        {
          'planId': '42',
          'offeringId': '4',
          'offeringCode': 'vault',
          'displayName': 'Vault',
          'productId': '7',
          'productCode': 'acme',
          'unitsPerPlan': 1,
          'settings': {},
          'resources': {},
          'isActive': true,
        },
      ],
      'isBundle': true,
      'isBase': true,
      'isAddOn': false,
      'isActive': true,
    };

void main() {
  group('Plan.fromJson', () {
    test('parses billing plan with string ids and offerings', () {
      final p = Plan.fromJson(_plan('quarterly'));
      expect(p.id, '42');
      expect(p.code, 'basic_bundle');
      expect(p.productId, '7');
      expect(p.productCode, 'acme');
      expect(p.productName, 'Acme');
      expect(p.trialDays, 14);
      expect(p.billingInterval, BillingInterval.quarterly);
      expect(p.basePrice, 9.5);
      expect(p.comingSoon, isFalse);
      expect(p.isBundle, isTrue);
      expect(p.isBase, isTrue);
      expect(p.isAddOn, isFalse);
      expect(p.offerings, hasLength(2));
      final seat = p.offerings.first;
      expect(seat.offeringCode, 'seat');
      expect(seat.offeringId, '3');
      expect(seat.unitsPerPlan, 2);
      expect(seat.settings['maxDevices'], 3);
      expect(seat.resources['storage_gb'], 10);
    });

    test('defaults optional fields', () {
      final p = Plan.fromJson({
        'id': 1,
        'code': 'pqc',
        'productId': 2,
        'productCode': 'acme',
        'name': 'PQC',
        'billingInterval': 'monthly',
        'basePrice': 3,
        'currency': 'USD',
        'comingSoon': true,
        'isActive': false,
      });
      expect(p.id, '1');
      expect(p.productId, '2');
      expect(p.offerings, isEmpty);
      expect(p.trialDays, isNull);
      expect(p.isBundle, isFalse);
      expect(p.comingSoon, isTrue);
      expect(p.isActive, isFalse);
    });
  });

  group('BillingApiClient.fetchPlans', () {
    test('sends surface, platform and quarterly interval', () async {
      final seen = <Uri>[];
      final client = MockClient((request) async {
        seen.add(request.url);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [_plan(request.url.queryParameters['billingInterval']!)],
          }),
          200,
        );
      });
      final api = BillingApiClient(
        baseUrl: 'https://billing.example.com',
        httpClient: client,
      );
      final catalog = await PlanCatalog.load(
        api,
        productId: '7',
        surface: 'desktop_app',
        platform: 'windows',
      );
      expect(seen, hasLength(3));
      expect(
        seen.map((u) => u.queryParameters['billingInterval']),
        containsAll(['monthly', 'quarterly', 'annual']),
      );
      for (final u in seen) {
        expect(u.path, '/api/v1/plans');
        expect(u.queryParameters['surface'], 'desktop_app');
        expect(u.queryParameters['platform'], 'windows');
        expect(u.queryParameters['productId'], '7');
        expect(u.queryParameters.containsKey('includeInactive'), isFalse);
      }
      expect(catalog.quarterly.single.billingInterval, 'quarterly');
      expect(catalog.all, hasLength(3));
      expect(catalog.byCode('basic_bundle'), isNotNull);
    });
  });

  test('shopItem uses the plan code as slug', () {
    const urls = BillingPortalUrls(portalBaseUrl: 'https://portal.example.com');
    final plan = Plan.fromJson(_plan('monthly'));
    expect(
      urls.shopItem(plan.code).toString(),
      'https://portal.example.com/shop/basic_bundle',
    );
  });
}

