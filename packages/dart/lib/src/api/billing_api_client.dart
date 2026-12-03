import 'dart:convert';
import 'dart:developer' as developer;

import 'package:http/http.dart' as http;

import '../exceptions/billing_sync_error.dart';
import '../logging/sdk_logger.dart';
import '../models/billing_stats.dart';
import '../models/plan.dart';

Map<String, dynamic> _unwrapData(Map<String, dynamic> json) {
  if (json.containsKey('data') && json['data'] is Map<String, dynamic>) {
    return json['data'] as Map<String, dynamic>;
  }
  return json;
}

List<dynamic> _unwrapList(Map<String, dynamic> json) {
  return json['data'] as List<dynamic>? ?? json['items'] as List<dynamic>? ?? [];
}

/// Result of syncing from the Billing API.
sealed class SyncResult {}

class SyncSuccess implements SyncResult {
  const SyncSuccess({
    required this.signedToken,
    this.etag,
  });

  final String signedToken;
  final String? etag;
}

class SyncNotModified implements SyncResult {
  const SyncNotModified({this.etag});
  final String? etag;
}

class SyncFailure implements SyncResult {
  const SyncFailure({required this.message, this.error});
  final String message;
  final BillingSyncError? error;
}

/// Result of ensuring billing context via `GET /api/v1/subscriptions/me`.
sealed class BootstrapResult {
  const BootstrapResult();
}

class BootstrapSuccess extends BootstrapResult {
  const BootstrapSuccess(this.stats);
  final PayingPartyBillingStats stats;
}

class BootstrapFailure extends BootstrapResult {
  const BootstrapFailure({required this.message, this.error});
  final String message;
  final BillingSyncError? error;
}

/// Strips trailing slashes and, if present, a trailing `/api/v1` or legacy
/// `/api/billing` segment so callers may pass the Billing host
/// (`https://billing.example.com`) or a full API base URL.
String normalizeBillingApiBaseUrl(String input) {
  var s = input.trim();
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  for (final suffix in const ['/api/v1', '/api/billing']) {
    if (s.toLowerCase().endsWith(suffix)) {
      s = s.substring(0, s.length - suffix.length);
      while (s.endsWith('/')) {
        s = s.substring(0, s.length - 1);
      }
      break;
    }
  }
  return s;
}

/// Minimal HTTP client for SDK routes only (license, bootstrap, public plans).
class BillingApiClient {
  BillingApiClient({required String baseUrl, http.Client? httpClient})
      : _baseUrl = _originWithTrailingSlash(normalizeBillingApiBaseUrl(baseUrl)),
        _http = httpClient ?? http.Client();

  final String _baseUrl;
  final http.Client _http;

  static String _originWithTrailingSlash(String origin) {
    if (origin.isEmpty) return origin;
    return origin.endsWith('/') ? origin : '$origin/';
  }

  /// GET `{origin}/api/v1/license` with billing access token.
  ///
  /// Pass [ifNoneMatch] (stored ETag) to receive [SyncNotModified] on HTTP 304.
  Future<SyncResult> fetchLicense({
    required String authorizationToken,
    String? payingPartyId,
    String? ifNoneMatch,
  }) async {
    final raw = authorizationToken.trim();
    if (raw.isEmpty) {
      BillingSdkLogger.warning('fetchLicense: authorization token empty');
      return const SyncFailure(message: 'Authorization token is required.');
    }
    final token = raw.toLowerCase().startsWith('bearer ') ? raw : 'Bearer $raw';
    final uri = Uri.parse('${_baseUrl}api/v1/license');
    final headers = <String, String>{'Authorization': token};
    final party = payingPartyId?.trim();
    if (party != null && party.isNotEmpty) {
      headers['X-Paying-Party-Id'] = party;
    }
    final etag = ifNoneMatch?.trim();
    if (etag != null && etag.isNotEmpty) {
      headers['If-None-Match'] = etag.startsWith('"') ? etag : '"$etag"';
    }

    BillingSdkLogger.info('fetchLicense: GET', uri.toString());

    try {
      final response = await _http.get(uri, headers: headers);
      final responseEtag = _readEtag(response.headers);

      if (response.statusCode == 304) {
        BillingSdkLogger.info('fetchLicense: not modified (304)');
        return SyncNotModified(etag: responseEtag ?? etag);
      }

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>?;
        final rawData = body?['data'];
        final data = rawData is Map<String, dynamic> ? rawData : body;
        final signed =
            data?['signedToken'] ?? data?['signed_token'] ?? data?['token'];

        if (signed is String && signed.isNotEmpty) {
          BillingSdkLogger.success(
            'fetchLicense: received signed token',
            '${signed.length} chars',
          );
          return SyncSuccess(signedToken: signed, etag: responseEtag);
        }

        final err = BillingSyncError(
          kind: BillingSyncErrorKind.invalidResponse,
          userMessage:
              'Invalid response from billing server. Try again or report this issue.',
          technicalDetail: 'fetchLicense: 200 without signedToken',
        );
        return SyncFailure(message: err.userMessage, error: err);
      }

      final err = billingSyncErrorFromHttp(
        statusCode: response.statusCode,
        operation: 'fetchLicense',
        responseBody: response.body,
      );
      return SyncFailure(message: err.userMessage, error: err);
    } catch (e, st) {
      final err = billingSyncErrorFromNetwork(e, operation: 'fetchLicense');
      developer.log('fetchLicense stack', name: 'BillingSdk', error: e, stackTrace: st);
      return SyncFailure(message: err.userMessage, error: err);
    }
  }

  /// GET `{origin}/api/v1/subscriptions/me` — org context for using-party sync.
  Future<BootstrapResult> ensureBillingContext({
    required String authorizationToken,
  }) async {
    final raw = authorizationToken.trim();
    if (raw.isEmpty) {
      return const BootstrapFailure(message: 'Authorization token is required.');
    }
    final token = raw.toLowerCase().startsWith('bearer ') ? raw : 'Bearer $raw';
    final uri = Uri.parse('${_baseUrl}api/v1/subscriptions/me');

    BillingSdkLogger.info('ensureBillingContext: GET', uri.toString());

    try {
      final response = await _http.get(uri, headers: {'Authorization': token});

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          final stats = PayingPartyBillingStats.fromJson(_unwrapData(body));
          return BootstrapSuccess(stats);
        }
        return BootstrapFailure(
          message: 'Invalid billing summary response.',
          error: const BillingSyncError(
            kind: BillingSyncErrorKind.invalidResponse,
            userMessage: 'Invalid billing summary response.',
          ),
        );
      }

      final err = billingSyncErrorFromHttp(
        statusCode: response.statusCode,
        operation: 'ensureBillingContext',
        responseBody: response.body,
      );
      return BootstrapFailure(message: err.userMessage, error: err);
    } catch (e, st) {
      final err = billingSyncErrorFromNetwork(e, operation: 'ensureBillingContext');
      developer.log('ensureBillingContext stack', name: 'BillingSdk', error: e, stackTrace: st);
      return BootstrapFailure(message: err.userMessage, error: err);
    }
  }

  /// GET `{origin}/api/v1/plans` — public catalog (no auth).
  Future<List<Plan>> fetchPlans({
    int? productId,
    String? billingInterval,
    bool includeInactive = false,
  }) async {
    final query = <String, String>{
      if (productId != null) 'productId': productId.toString(),
      if (billingInterval != null) 'billingInterval': billingInterval,
      if (includeInactive) 'includeInactive': 'true',
    };
    final uri = Uri.parse('${_baseUrl}api/v1/plans').replace(queryParameters: query);

    BillingSdkLogger.info('fetchPlans: GET', uri.toString());

    try {
      final response = await _http.get(uri);
      if (response.statusCode != 200) {
        BillingSdkLogger.error('fetchPlans: HTTP ${response.statusCode}');
        return [];
      }
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) return [];
      return _unwrapList(body)
          .whereType<Map<String, dynamic>>()
          .map(Plan.fromJson)
          .toList();
    } catch (e) {
      BillingSdkLogger.error('fetchPlans: failed', '$e');
      return [];
    }
  }

  /// POST `{origin}/api/v1/license/devices` — bind public JWK to a seat.
  Future<Map<String, dynamic>> bindLicenseDevice({
    required String authorizationToken,
    required Map<String, dynamic> publicJwk,
    required String friendlyName,
    String? subscriptionId,
    String? replaceSki,
    String platform = 'desktop',
    bool issueLicense = true,
  }) async {
    final raw = authorizationToken.trim();
    if (raw.isEmpty) {
      throw StateError('Authorization token is required.');
    }
    final token = raw.toLowerCase().startsWith('bearer ') ? raw : 'Bearer $raw';
    final uri = Uri.parse('${_baseUrl}api/v1/license/devices');
    final response = await _http.post(
      uri,
      headers: {
        'Authorization': token,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'publicJwk': publicJwk,
        'friendlyName': friendlyName,
        if (subscriptionId != null) 'subscriptionId': subscriptionId,
        if (replaceSki != null) 'replaceSki': replaceSki,
        'platform': platform,
        'issueLicense': issueLicense,
      }),
    );
    final body = jsonDecode(response.body) as Map<String, dynamic>? ?? {};
    if (response.statusCode == 409) {
      final err = BillingSyncError(
        kind: BillingSyncErrorKind.conflict,
        userMessage: body['error'] as String? ?? 'Device limit reached',
        technicalDetail: body['code'] as String? ?? 'DEVICE_LIMIT_REACHED',
        details: body['details'],
      );
      throw err;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw billingSyncErrorFromHttp(
        statusCode: response.statusCode,
        operation: 'bindLicenseDevice',
        responseBody: response.body,
      );
    }
    return _unwrapData(body);
  }

  /// GET `{origin}/api/v1/license/devices` — assigned seats and bound devices.
  Future<Map<String, dynamic>> listLicenseDevices({
    required String authorizationToken,
  }) async {
    final raw = authorizationToken.trim();
    if (raw.isEmpty) {
      throw StateError('Authorization token is required.');
    }
    final token = raw.toLowerCase().startsWith('bearer ') ? raw : 'Bearer $raw';
    final uri = Uri.parse('${_baseUrl}api/v1/license/devices');
    final response = await _http.get(uri, headers: {'Authorization': token});
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw billingSyncErrorFromHttp(
        statusCode: response.statusCode,
        operation: 'listLicenseDevices',
        responseBody: response.body,
      );
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>? ?? {};
    return _unwrapData(body);
  }

  /// DELETE `{origin}/api/v1/license/devices/:ski` — revoke a bound device.
  Future<void> revokeLicenseDevice({
    required String authorizationToken,
    required String ski,
    String? deviceId,
    String? subscriptionId,
  }) async {
    final raw = authorizationToken.trim();
    if (raw.isEmpty) {
      throw StateError('Authorization token is required.');
    }
    final token = raw.toLowerCase().startsWith('bearer ') ? raw : 'Bearer $raw';
    final query = <String, String>{
      if (deviceId != null && deviceId.trim().isNotEmpty) 'deviceId': deviceId.trim(),
      if (subscriptionId != null && subscriptionId.trim().isNotEmpty)
        'subscriptionId': subscriptionId.trim(),
    };
    final uri = Uri.parse('${_baseUrl}api/v1/license/devices/${Uri.encodeComponent(ski)}')
        .replace(queryParameters: query.isEmpty ? null : query);
    final response = await _http.delete(uri, headers: {'Authorization': token});
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw billingSyncErrorFromHttp(
        statusCode: response.statusCode,
        operation: 'revokeLicenseDevice',
        responseBody: response.body,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Server-side trials (`/api/v1/trials`). Bearer billing access token of a
  // signed-in owner; the server binds start/conversion to that session.
  // Unrelated to the local trial manager (sComm), which is unchanged.
  // ---------------------------------------------------------------------------

  /// GET `/api/v1/trials/eligibility` — advisory; `{eligible, reason?, grant?, serverTime}`.
  Future<Map<String, dynamic>> trialEligibility({
    required String authorizationToken,
    required String productCode,
    required String planCode,
  }) =>
      _trialCall(
        'GET',
        Uri.parse('${_baseUrl}api/v1/trials/eligibility').replace(
          queryParameters: {'productCode': productCode, 'planCode': planCode},
        ),
        authorizationToken,
        'trialEligibility',
      );

  /// POST `/api/v1/trials` — starts the organization's trial, or returns its
  /// existing grant. Duration, seats and permissions come from the server.
  Future<Map<String, dynamic>> startTrial({
    required String authorizationToken,
    required String productCode,
    required String planCode,
  }) =>
      _trialCall(
        'POST',
        Uri.parse('${_baseUrl}api/v1/trials'),
        authorizationToken,
        'startTrial',
        body: {'productCode': productCode, 'planCode': planCode},
      );

  /// GET `/api/v1/trials/:grantId` — status with `serverTime`.
  Future<Map<String, dynamic>> getTrial({
    required String authorizationToken,
    required String grantId,
  }) =>
      _trialCall(
        'GET',
        Uri.parse('${_baseUrl}api/v1/trials/${Uri.encodeComponent(grantId)}'),
        authorizationToken,
        'getTrial',
      );

  /// POST `/api/v1/trials/:grantId/conversion` — [seatIds] null: automatic.
  Future<Map<String, dynamic>> convertTrial({
    required String authorizationToken,
    required String grantId,
    List<String>? seatIds,
  }) =>
      _trialCall(
        'POST',
        Uri.parse('${_baseUrl}api/v1/trials/${Uri.encodeComponent(grantId)}/conversion'),
        authorizationToken,
        'convertTrial',
        body: {'seatIds': ?seatIds},
      );

  Future<Map<String, dynamic>> _trialCall(
    String method,
    Uri uri,
    String authorizationToken,
    String operation, {
    Map<String, dynamic>? body,
  }) async {
    final raw = authorizationToken.trim();
    if (raw.isEmpty) {
      throw StateError('Authorization token is required.');
    }
    final headers = {
      'Authorization': raw.toLowerCase().startsWith('bearer ') ? raw : 'Bearer $raw',
      if (body != null) 'Content-Type': 'application/json',
    };
    final response = method == 'POST'
        ? await _http.post(uri, headers: headers, body: jsonEncode(body))
        : await _http.get(uri, headers: headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw billingSyncErrorFromHttp(
        statusCode: response.statusCode,
        operation: operation,
        responseBody: response.body,
      );
    }
    return _unwrapData(jsonDecode(response.body) as Map<String, dynamic>? ?? {});
  }

  void close() => _http.close();

  static String? _readEtag(Map<String, String> headers) {
    final raw = headers['etag'] ?? headers['ETag'];
    if (raw == null || raw.isEmpty) return null;
    return raw.replaceAll('"', '').replaceFirst(RegExp(r'^W/'), '');
  }
}
