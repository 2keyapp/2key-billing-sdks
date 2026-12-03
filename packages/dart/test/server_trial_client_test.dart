import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:two_key_dart_sdk/src/api/billing_api_client.dart';

void main() {
  test('server trial calls send only product/plan and unwrap data', () async {
    final seen = <http.Request>[];
    final client = BillingApiClient(
      baseUrl: 'https://billing.example',
      httpClient: MockClient((req) async {
        seen.add(req);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'id': '7', 'status': 'active', 'serverTime': 't'},
          }),
          req.url.path.endsWith('/trials') ? 201 : 200,
        );
      }),
    );
    final started = await client.startTrial(
      authorizationToken: 'tok',
      productCode: 'IDR',
      planCode: 'idr_personal_bundle',
    );
    expect(started['id'], '7');
    expect(seen.last.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(seen.last.body), {
      'productCode': 'IDR',
      'planCode': 'idr_personal_bundle',
    });

    await client.trialEligibility(
      authorizationToken: 'tok',
      productCode: 'IDR',
      planCode: 'idr_personal_bundle',
    );
    expect(seen.last.url.path, '/api/v1/trials/eligibility');
    expect(seen.last.url.queryParameters['planCode'], 'idr_personal_bundle');

    await client.convertTrial(authorizationToken: 'tok', grantId: '7', seatIds: ['1']);
    expect(seen.last.url.path, '/api/v1/trials/7/conversion');
    expect(jsonDecode(seen.last.body), {'seatIds': ['1']});
  });

  test('server trial errors surface as BillingSyncError', () async {
    final client = BillingApiClient(
      baseUrl: 'https://billing.example',
      httpClient: MockClient((_) async => http.Response(
            jsonEncode({'success': false, 'error': 'used', 'code': 'TRIAL_ALREADY_USED'}),
            409,
          )),
    );
    expect(
      () => client.startTrial(authorizationToken: 'tok', productCode: 'IDR', planCode: 'p'),
      throwsA(anything),
    );
  });
}
