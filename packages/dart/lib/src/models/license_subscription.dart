import 'jwt_payload_keys.dart';

/// Product a license subscription belongs to.
class LicenseProductRef {
  const LicenseProductRef({required this.code, required this.name});

  final String code;
  final String name;
}

/// Plan a license subscription bought.
class LicensePlanRef {
  const LicensePlanRef({
    required this.code,
    required this.name,
    required this.isBundle,
  });

  final String code;
  final String name;

  /// True when the plan contains more than one offering.
  final bool isBundle;
}

/// One subscription on a license (payload v4), with what it grants.
///
/// [offerings] and [resources] are already multiplied by the server
/// (quantity × units per plan × amount). Clients only add them up.
class LicenseSubscription {
  const LicenseSubscription({
    required this.subscriptionId,
    required this.payingPartyId,
    required this.product,
    required this.plan,
    required this.quantity,
    required this.status,
    required this.billingInterval,
    required this.validFrom,
    required this.validUntil,
    this.offerings = const {},
    this.resources = const {},
  });

  final String subscriptionId;

  /// Paying party that pays for this subscription. Differs from the license's
  /// top-level paying party when an organization pays for the holder's seat.
  final String payingPartyId;
  final LicenseProductRef product;
  final LicensePlanRef plan;
  final int quantity;

  /// `active`, `trialing`, …
  final String status;

  /// `monthly`, `quarterly` or `annual`.
  final String billingInterval;
  final DateTime validFrom;

  /// End of the current period. After this the subscription is not counted.
  final DateTime validUntil;

  /// Offering code → granted units.
  final Map<String, int> offerings;

  /// Resource key → granted amount.
  final Map<String, num> resources;

  /// Status is `active` or `trialing`.
  bool get hasActiveStatus {
    final s = status.toLowerCase();
    return s == 'active' || s == 'trialing';
  }

  /// The current period has ended at [now] (`validUntil` is not after it).
  bool hasEndedAt(DateTime now) => !validUntil.isAfter(now);

  /// Counted at [now]: active or trialing, and not ended.
  bool isLiveAt(DateTime now) => hasActiveStatus && !hasEndedAt(now);

  factory LicenseSubscription.fromJson(Map<String, dynamic> json) {
    String requireString(String key) {
      final v = idString(json[key]);
      if (v == null) {
        throw FormatException('subscriptions[].$key required.');
      }
      return v;
    }

    int requireInt(String key) {
      final v = parseInt(json[key]);
      if (v == null) {
        throw FormatException('subscriptions[].$key required (number).');
      }
      return v;
    }

    final productRaw = asJsonObject(json['product']);
    if (productRaw == null) {
      throw const FormatException('subscriptions[].product object required.');
    }
    final planRaw = asJsonObject(json['plan']);
    if (planRaw == null) {
      throw const FormatException('subscriptions[].plan object required.');
    }
    final productCode = idString(productRaw['code']);
    final planCode = idString(planRaw['code']);
    if (productCode == null) {
      throw const FormatException('subscriptions[].product.code required.');
    }
    if (planCode == null) {
      throw const FormatException('subscriptions[].plan.code required.');
    }
    final productName = productRaw['name'];
    final planName = planRaw['name'];

    final offerings = <String, int>{};
    final offeringsRaw = asJsonObject(json['offerings']);
    if (offeringsRaw == null) {
      throw const FormatException('subscriptions[].offerings object required.');
    }
    offeringsRaw.forEach((code, value) {
      final n = parseInt(value);
      if (n == null) {
        throw FormatException(
          'subscriptions[].offerings.$code must be a number.',
        );
      }
      offerings[code] = n;
    });

    final resources = <String, num>{};
    final resourcesRaw = asJsonObject(json['resources']);
    if (resourcesRaw == null) {
      throw const FormatException('subscriptions[].resources object required.');
    }
    resourcesRaw.forEach((key, value) {
      if (value is! num) {
        throw FormatException(
          'subscriptions[].resources.$key must be a number.',
        );
      }
      resources[key] = value;
    });

    return LicenseSubscription(
      subscriptionId: requireString('subscription_id'),
      payingPartyId: requireString('paying_party_id'),
      product: LicenseProductRef(
        code: productCode,
        name: productName is String ? productName : productCode,
      ),
      plan: LicensePlanRef(
        code: planCode,
        name: planName is String ? planName : planCode,
        isBundle: planRaw['is_bundle'] == true,
      ),
      quantity: requireInt('quantity'),
      status: requireString('status'),
      billingInterval: idString(json['billing_interval']) ?? '',
      validFrom: dateTimeFromUnixSeconds(requireInt('valid_from')),
      validUntil: dateTimeFromUnixSeconds(requireInt('valid_until')),
      offerings: Map.unmodifiable(offerings),
      resources: Map.unmodifiable(resources),
    );
  }
}
