/// One offering composed into a [Plan], with its count in the plan.
class PlanOfferingLink {
  const PlanOfferingLink({
    required this.planId,
    required this.offeringId,
    required this.offeringCode,
    required this.displayName,
    required this.productId,
    required this.productCode,
    required this.unitsPerPlan,
    this.settings = const {},
    this.resources = const {},
    this.isActive = true,
  });

  /// Bigint id, serialised by billing as a decimal string.
  final String planId;
  final String offeringId;
  final String offeringCode;
  final String displayName;
  final String productId;
  final String productCode;

  /// Units of this offering in one plan.
  final int unitsPerPlan;

  /// Billing rules in the seed's camelCase shape.
  final Map<String, dynamic> settings;

  /// Amount of each resource one unit of the offering grants.
  final Map<String, num> resources;
  final bool isActive;

  factory PlanOfferingLink.fromJson(Map<String, dynamic> j) {
    final settings = j['settings'];
    final resources = j['resources'];
    return PlanOfferingLink(
      planId: _idString(j['planId']),
      offeringId: _idString(j['offeringId']),
      offeringCode: j['offeringCode'] as String? ?? '',
      displayName: j['displayName'] as String? ?? '',
      productId: _idString(j['productId']),
      productCode: j['productCode'] as String? ?? '',
      unitsPerPlan: (j['unitsPerPlan'] as num?)?.toInt() ?? 1,
      settings:
          settings is Map ? Map<String, dynamic>.from(settings) : const {},
      resources: resources is Map
          ? {
              for (final e in resources.entries)
                if (e.value is num) e.key.toString(): e.value as num,
            }
          : const {},
      isActive: j['isActive'] as bool? ?? true,
    );
  }
}

/// Public catalog plan from `GET /api/v1/plans` (no auth required).
///
/// Ids are bigints that billing serialises as decimal strings.
class Plan {
  const Plan({
    required this.id,
    required this.code,
    required this.productId,
    required this.productCode,
    this.productName,
    required this.name,
    this.description,
    this.trialDays,
    required this.billingInterval,
    required this.basePrice,
    required this.currency,
    this.comingSoon = false,
    this.offerings = const [],
    this.isBundle = false,
    this.isBase = false,
    this.isAddOn = false,
    this.isActive = true,
  });

  final String id;

  /// The merchant's stable plan code (unique in the catalog). Also the portal
  /// shop slug (see `BillingPortalUrls.shopItem`).
  final String code;
  final String productId;
  final String productCode;
  final String? productName;
  final String name;
  final String? description;
  final int? trialDays;

  /// One of [BillingInterval] values.
  final String billingInterval;
  final double basePrice;
  final String currency;

  /// Announced in the shop without a price (with [isActive] false).
  final bool comingSoon;

  /// Offerings composed into this plan, with units.
  final List<PlanOfferingLink> offerings;

  /// More than one offering.
  final bool isBundle;

  /// Has an offering that requires nothing: its subscription is a seat.
  final bool isBase;

  /// Every offering requires something: added to a seat.
  final bool isAddOn;
  final bool isActive;

  factory Plan.fromJson(Map<String, dynamic> j) {
    final offerings = j['offerings'];
    return Plan(
      id: _idString(j['id']),
      code: j['code'] as String? ?? '',
      productId: _idString(j['productId']),
      productCode: j['productCode'] as String? ?? '',
      productName: j['productName'] as String?,
      name: j['name'] as String? ?? '',
      description: j['description'] as String?,
      trialDays: (j['trialDays'] as num?)?.toInt(),
      billingInterval: j['billingInterval'] as String? ?? '',
      basePrice: (j['basePrice'] as num?)?.toDouble() ??
          double.tryParse('${j['basePrice']}') ??
          0,
      currency: j['currency'] as String? ?? '',
      comingSoon: j['comingSoon'] as bool? ?? false,
      offerings: offerings is List
          ? offerings
              .whereType<Map>()
              .map((e) => PlanOfferingLink.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      isBundle: j['isBundle'] as bool? ?? false,
      isBase: j['isBase'] as bool? ?? false,
      isAddOn: j['isAddOn'] as bool? ?? false,
      isActive: j['isActive'] as bool? ?? true,
    );
  }
}

String _idString(dynamic value) {
  if (value == null) return '';
  if (value is num) return value.toInt().toString();
  return value.toString();
}

/// Server billing interval values (`monthly`, `quarterly`, `annual`).
abstract final class BillingInterval {
  static const monthly = 'monthly';
  static const quarterly = 'quarterly';
  static const annual = 'annual';
  static const yearly = annual;
}
