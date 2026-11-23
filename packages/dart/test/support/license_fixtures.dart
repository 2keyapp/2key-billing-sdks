import 'dart:convert';
import 'dart:io';

/// Reads a shared file from `conformance/fixtures`.
Map<String, dynamic> readFixture(String name) {
  for (final dir in const [
    '../../conformance/fixtures',
    '../conformance/fixtures',
    'conformance/fixtures',
  ]) {
    final file = File('$dir/$name');
    if (file.existsSync()) {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    }
  }
  throw StateError('conformance fixture not found: $name');
}

/// Raw text of a shared fixture (for parsers that take a JSON string).
String readFixtureText(String name) => jsonEncode(readFixture(name));

/// `claims` of a license fixture, deep-copied so tests may edit it.
Map<String, dynamic> fixtureClaims(String name) =>
    jsonDecode(jsonEncode(readFixture(name)['claims'])) as Map<String, dynamic>;

/// A v4 subscription claim with neutral defaults.
Map<String, dynamic> subscriptionClaim({
  required String id,
  String payingPartyId = 'pp_acme_1',
  String planCode = 'base',
  bool isBundle = false,
  int quantity = 1,
  String status = 'active',
  int validUntil = 4102444800,
  Map<String, int>? offerings,
  Map<String, num> resources = const {},
}) => {
  'subscription_id': id,
  'paying_party_id': payingPartyId,
  'product': {'code': 'acme', 'name': 'Acme'},
  'plan': {'code': planCode, 'name': planCode, 'is_bundle': isBundle},
  'quantity': quantity,
  'status': status,
  'billing_interval': 'annual',
  'valid_from': 1700000000,
  'valid_until': validUntil,
  'offerings': offerings ?? {planCode: quantity},
  'resources': resources,
};

/// v4 license claims with neutral defaults.
Map<String, dynamic> licenseClaims({
  String payingPartyId = 'pp_acme_1',
  List<Map<String, dynamic>> subscriptions = const [],
  List<Map<String, dynamic>> devices = const [],
  int? iat,
}) => {
  'payload_version': 4,
  'iss': 'https://billing.example.com',
  'aud': 'billing-license',
  'iat': iat ?? 1700000000,
  'paying_party': {
    'id': payingPartyId,
    'billing_email': 'billing@acme.example',
    'organization_name': 'Acme',
  },
  'using_party': {
    'identity_provider': 'better-auth',
    'identity_subject': 'user-1',
  },
  'devices': devices,
  'subscriptions': subscriptions,
};
