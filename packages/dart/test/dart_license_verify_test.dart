import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:two_key_dart_sdk/src/keys/default_public_key.dart';
import 'package:two_key_dart_sdk/src/license/dart_license_verify.dart';
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';

import 'support/license_fixtures.dart';

// Matches lib/src/keys/default_public_key.dart (ES256)
const _ecPrivKeyPem = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgK/simzQCmAKvxHnO
2MWKGeTUNj2JL+HkZ8AGJ/oqwHKhRANCAAR4RUKisdiV4QRd6cJ/Y1RArTyevrrH
DcI/h/+lbVcG6QaSXALyCF6lcToJ8+hbIYYbxzle8zsSlDJmrlVpZ5qd
-----END PRIVATE KEY-----''';

String _token({List<int>? validUntils}) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final ends = validUntils ?? [now + const Duration(days: 30).inSeconds];
  final claims = licenseClaims(
    payingPartyId: 'party_456',
    iat: now,
    subscriptions: [
      for (final (i, end) in ends.indexed)
        subscriptionClaim(
          id: 'sub_$i',
          payingPartyId: 'party_456',
          validUntil: end,
        ),
    ],
  );
  return JWT(
    claims,
  ).sign(ECPrivateKey(_ecPrivKeyPem), algorithm: JWTAlgorithm.ES256);
}

void main() {
  setUp(() {
    BillingSdk.resetForTesting();
    BillingSdk.configure(
      billingApiBaseUrl: 'https://billing.example.com',
      publicKeyPem: defaultPublicKeyPem,
    );
  });

  tearDown(BillingSdk.resetForTesting);

  test('Dart path verifies a valid ES256 license without two_key_core', () {
    final result = BillingSdk.verifyAndDecode(_token());
    expect(result, isA<VerifySuccess>());
    expect((result as VerifySuccess).payload.payingParty.id, 'party_456');
    expect(BillingSdk.getPayload()?.payingParty.id, 'party_456');
  });

  test('Dart path rejects a malformed token', () {
    final result = BillingSdk.verifyAndDecode('not-a-jwt');
    expect(result, isA<VerifyFailure>());
    expect(
      (result as VerifyFailure).error.reason,
      BillingTokenErrorReason.malformed,
    );
  });

  test('Dart path rejects a token signed with another key', () {
    BillingSdk.resetForTesting();
    BillingSdk.configure(
      billingApiBaseUrl: 'https://billing.example.com',
      publicKeyPem: '''
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE3mY6OkUFDL9vYyYa+Ipb2cqCZVP7
GahkXZM4YU68XGhQmfCLONC58SfzB9gINYdQRtxcg0LHVfTUcdp/Wqt9rw==
-----END PUBLIC KEY-----
''',
    );
    final result = BillingSdk.verifyAndDecode(_token());
    expect(result, isA<VerifyFailure>());
    expect(
      (result as VerifyFailure).error.reason,
      BillingTokenErrorReason.invalidSignature,
    );
  });

  test('Dart path accepts a snapshot with no JWT exp', () {
    final result = verifyLicenseJwtDart(
      jwt: _token(),
      publicKeyPem: defaultPublicKeyPem,
    );
    expect(result, isA<VerifySuccess>());
  });

  test('Dart path accepts a license where only some subscriptions ended', () {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final result = verifyLicenseJwtDart(
      jwt: _token(validUntils: [now - 60, now + 3600]),
      publicKeyPem: defaultPublicKeyPem,
    );
    expect(result, isA<VerifySuccess>());
    final payload = (result as VerifySuccess).payload;
    expect(payload.processor().plans(), {'base': 1});
  });

  test('Dart path rejects when every subscription has ended', () {
    final past = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60;
    final result = verifyLicenseJwtDart(
      jwt: _token(validUntils: [past, past - 10]),
      publicKeyPem: defaultPublicKeyPem,
    );
    expect(result, isA<VerifyFailure>());
    expect(
      (result as VerifyFailure).error.reason,
      BillingTokenErrorReason.expired,
    );
  });

  test('Dart path refuses a v3 license as missing claims', () {
    final claims = licenseClaims()..['payload_version'] = 3;
    final jwt = JWT(
      claims,
    ).sign(ECPrivateKey(_ecPrivKeyPem), algorithm: JWTAlgorithm.ES256);
    final result = verifyLicenseJwtDart(
      jwt: jwt,
      publicKeyPem: defaultPublicKeyPem,
    );
    expect(result, isA<VerifyFailure>());
    expect(
      (result as VerifyFailure).error.reason,
      BillingTokenErrorReason.missingClaims,
    );
  });
}
