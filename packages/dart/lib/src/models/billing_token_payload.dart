import '../catalog/offering_catalog.dart';
import '../license/license_processor.dart';
import 'jwt_payload_keys.dart';
import 'license_subscription.dart';
import 'paying_party.dart';

/// Verified license claims (payload version 4).
///
/// Holds the raw signed data. Sums and gates live in [LicenseProcessor]
/// ([processor]); this class does no arithmetic.
class BillingTokenPayload {
  const BillingTokenPayload({
    required this.payingParty,
    required this.usingParty,
    required this.subscriptions,
    this.devices = const [],
    this.payloadVersion = supportedPayloadVersion,
    this.issuedAt,
    this.issuer,
    this.audience,
  });

  /// The only license payload version this SDK reads.
  static const int supportedPayloadVersion = 4;

  final int payloadVersion;
  final DateTime? issuedAt;
  final String? issuer;
  final String? audience;
  final PayingParty payingParty;
  final LicenseUsingParty usingParty;

  /// Every device the license covers.
  final List<LicenseDeviceClaim> devices;
  final List<LicenseSubscription> subscriptions;

  /// Parses verified JWT claims. Throws [FormatException] when a required
  /// field is missing or `payload_version` is not 4.
  factory BillingTokenPayload.fromJson(Map<String, dynamic> json) {
    final version = parseInt(json['payload_version']);
    if (version == null) {
      throw const FormatException('payload_version (number) required.');
    }
    if (version != supportedPayloadVersion) {
      throw FormatException(
        'Unsupported license payload_version $version; this SDK reads '
        'version $supportedPayloadVersion only. Get a new license from the '
        'billing portal.',
      );
    }
    final payingPartyRaw = asJsonObject(json['paying_party']);
    if (payingPartyRaw == null) {
      throw const FormatException('paying_party object required.');
    }
    final usingPartyRaw = asJsonObject(json['using_party']);
    if (usingPartyRaw == null) {
      throw const FormatException('using_party object required.');
    }
    final subscriptionsRaw = json['subscriptions'];
    if (subscriptionsRaw is! List) {
      throw const FormatException('subscriptions array required.');
    }
    final subscriptions = <LicenseSubscription>[];
    for (var i = 0; i < subscriptionsRaw.length; i++) {
      final item = asJsonObject(subscriptionsRaw[i]);
      if (item == null) {
        throw FormatException('subscriptions[$i] must be an object.');
      }
      subscriptions.add(LicenseSubscription.fromJson(item));
    }
    final devicesRaw = json['devices'];
    if (devicesRaw is! List) {
      throw const FormatException('devices array required.');
    }
    final devices = <LicenseDeviceClaim>[];
    for (var i = 0; i < devicesRaw.length; i++) {
      final item = asJsonObject(devicesRaw[i]);
      if (item == null) {
        throw FormatException('devices[$i] must be an object.');
      }
      devices.add(LicenseDeviceClaim.fromJson(item));
    }
    final iat = parseInt(json['iat']);
    final iss = json['iss'];
    final aud = json['aud'];
    return BillingTokenPayload(
      payloadVersion: version,
      payingParty: PayingParty.fromJson(payingPartyRaw),
      usingParty: LicenseUsingParty.fromJson(usingPartyRaw),
      devices: List.unmodifiable(devices),
      subscriptions: List.unmodifiable(subscriptions),
      issuedAt: iat != null ? dateTimeFromUnixSeconds(iat) : null,
      issuer: iss is String ? iss : null,
      audience: aud is String ? aud : null,
    );
  }

  /// One view over several verified licenses for the same device (billing
  /// signs one per organization membership).
  ///
  /// Subscriptions are joined in order; a repeated `subscriptionId` keeps the
  /// first. Devices are joined and deduplicated by SKI. [payingParty],
  /// [usingParty] and the issuer fields come from the first license.
  factory BillingTokenPayload.merge(List<BillingTokenPayload> payloads) {
    if (payloads.isEmpty) {
      throw ArgumentError('At least one license is required.');
    }
    if (payloads.length == 1) return payloads.single;
    final first = payloads.first;
    final seenSubscriptions = <String>{};
    final seenSkis = <String>{};
    return BillingTokenPayload(
      payloadVersion: first.payloadVersion,
      payingParty: first.payingParty,
      usingParty: first.usingParty,
      issuedAt: first.issuedAt,
      issuer: first.issuer,
      audience: first.audience,
      subscriptions: List.unmodifiable([
        for (final p in payloads)
          for (final s in p.subscriptions)
            if (seenSubscriptions.add(s.subscriptionId)) s,
      ]),
      devices: List.unmodifiable([
        for (final p in payloads)
          for (final d in p.devices)
            if (seenSkis.add(d.ski)) d,
      ]),
    );
  }

  /// Sums and gates over this license. [catalog] drops codes the host does
  /// not know (fail closed); [clock] defaults to `DateTime.now`.
  LicenseProcessor processor({
    OfferingCatalog? catalog,
    DateTime Function()? clock,
  }) => LicenseProcessor(this, catalog: catalog, clock: clock);

  /// Subscription ids in license order.
  List<String> get subscriptionIds =>
      subscriptions.map((s) => s.subscriptionId).toList();

  /// Billing email of the paying party, or null when empty.
  String? get email =>
      payingParty.billingEmail.isNotEmpty ? payingParty.billingEmail : null;

  /// Whether the license lists [subscriptionId] (ended or not).
  bool hasSubscription(String subscriptionId) =>
      subscriptions.any((s) => s.subscriptionId == subscriptionId);

  /// Subscriptions an organization pays for: their paying party is not the
  /// license holder's own (top-level [payingParty]). Hosts use this to hide
  /// buying from people whose seats are managed by an organization.
  List<LicenseSubscription> get organizationPaidSubscriptions => [
    for (final s in subscriptions)
      if (s.payingPartyId != payingParty.id) s,
  ];

  /// True when every subscription is paid by an organization (and there is
  /// at least one).
  bool get isOrganizationManaged =>
      subscriptions.isNotEmpty &&
      organizationPaidSubscriptions.length == subscriptions.length;

  /// True when the license has subscriptions and every one has ended at
  /// [now] (default: current time). A license with at least one subscription
  /// not ended is usable; ended subscriptions are simply not counted.
  bool allSubscriptionsEnded({DateTime? now}) {
    final at = now ?? DateTime.now();
    return subscriptions.isNotEmpty &&
        subscriptions.every((s) => s.hasEndedAt(at));
  }

  /// True when [ski] is one of the license's [devices].
  bool listsSki(String ski) {
    final needle = ski.trim();
    if (needle.isEmpty) return false;
    return devices.any((d) => d.ski == needle);
  }

  /// True when [localSki] is listed, or when no device is bound yet.
  bool allowsDevice(String localSki) => devices.isEmpty || listsSki(localSki);
}
