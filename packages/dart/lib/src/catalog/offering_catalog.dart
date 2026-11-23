import 'dart:convert';

/// Host catalog read from the billing catalog export (`billing-seed export`,
/// `exportVersion` 1).
///
/// A host bundles that JSON at build time (it never fetches it). The catalog
/// gives names, flags, settings and list prices for the codes a license
/// carries. Passed to [LicenseProcessor], codes the catalog does not know are
/// dropped (fail closed). [forHost] narrows it to one host's surfaces.
class OfferingCatalog {
  const OfferingCatalog({
    this.surfaces = const [],
    this.platforms = const [],
    this.hosts = const {},
    this.products = const {},
    this.offerings = const {},
    this.plans = const {},
    this.resources = const {},
    this.hostKey,
  });

  /// The export format version this SDK reads.
  static const int supportedExportVersion = 1;

  /// Tenant vocabulary for offering `settings.surfaces`.
  final List<String> surfaces;

  /// Tenant vocabulary for offering `settings.platforms`.
  final List<String> platforms;

  /// Host rules by host key.
  final Map<String, CatalogHost> hosts;

  /// Products by product code.
  final Map<String, CatalogProduct> products;

  /// Offerings by offering code (all products).
  final Map<String, CatalogOffering> offerings;

  /// Plans by plan code (all products).
  final Map<String, CatalogPlan> plans;

  /// Resources by resource key (all products).
  final Map<String, CatalogResource> resources;

  /// Set when this catalog was narrowed with [forHost].
  final String? hostKey;

  /// Parses the export JSON text.
  factory OfferingCatalog.parse(String jsonText) {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map) {
      throw const FormatException('catalog export must be a JSON object');
    }
    return OfferingCatalog.fromJson(Map<String, dynamic>.from(decoded));
  }

  /// Parses the decoded export object.
  factory OfferingCatalog.fromJson(Map<String, dynamic> json) {
    final version = json['exportVersion'];
    if (version != supportedExportVersion) {
      throw FormatException(
        'catalog exportVersion $version is not supported; '
        'expected $supportedExportVersion',
      );
    }
    final hosts = <String, CatalogHost>{};
    _object(json['hosts'] ?? const {}, 'hosts').forEach((key, value) {
      hosts[key] = CatalogHost.fromJson(_object(value, 'hosts.$key'));
    });

    final products = <String, CatalogProduct>{};
    final offerings = <String, CatalogOffering>{};
    final plans = <String, CatalogPlan>{};
    final resources = <String, CatalogResource>{};
    _object(json['products'], 'products').forEach((productCode, rawProduct) {
      final label = 'products.$productCode';
      final product = _object(rawProduct, label);
      products[productCode] = CatalogProduct(
        code: productCode,
        displayName: _string(product['displayName']) ?? productCode,
        description: _string(product['description']),
        isActive: product['isActive'] != false,
      );
      _object(product['resources'] ?? const {}, '$label.resources').forEach((
        key,
        value,
      ) {
        final row = _object(value, '$label.resources.$key');
        resources.putIfAbsent(
          key,
          () => CatalogResource(
            key: key,
            productCode: productCode,
            displayName: _string(row['displayName']) ?? key,
            unit: _string(row['unit']) ?? '',
          ),
        );
      });
      _object(product['offerings'] ?? const {}, '$label.offerings').forEach((
        code,
        value,
      ) {
        offerings.putIfAbsent(
          code,
          () => CatalogOffering.fromJson(
            code,
            productCode,
            _object(value, '$label.offerings.$code'),
          ),
        );
      });
      _object(product['plans'] ?? const {}, '$label.plans').forEach((
        code,
        value,
      ) {
        plans.putIfAbsent(
          code,
          () => CatalogPlan.fromJson(
            code,
            productCode,
            _object(value, '$label.plans.$code'),
          ),
        );
      });
    });

    return OfferingCatalog(
      surfaces: _strings(json['surfaces'], 'surfaces'),
      platforms: _strings(json['platforms'], 'platforms'),
      hosts: Map.unmodifiable(hosts),
      products: Map.unmodifiable(products),
      offerings: Map.unmodifiable(offerings),
      plans: Map.unmodifiable(plans),
      resources: Map.unmodifiable(resources),
    );
  }

  /// This catalog narrowed to the offerings host [key] sells: an offering
  /// with one of the host's surfaces whose platforms are not all excluded.
  /// Plans keep when any of their offerings stays; resources keep when a
  /// kept offering grants them. Throws [ArgumentError] for an unknown host.
  OfferingCatalog forHost(String key) {
    final host = hosts[key];
    if (host == null) {
      throw ArgumentError.value(key, 'hostKey', 'unknown catalog host');
    }
    final kept = <String, CatalogOffering>{
      for (final o in offerings.values)
        if (host.sells(o)) o.code: o,
    };
    final keptPlans = <String, CatalogPlan>{
      for (final p in plans.values)
        if (p.offerings.keys.any(kept.containsKey)) p.code: p,
    };
    final grantedKeys = {for (final o in kept.values) ...o.resources.keys};
    final keptResources = <String, CatalogResource>{
      for (final r in resources.values)
        if (grantedKeys.contains(r.key)) r.key: r,
    };
    final productCodes = {for (final o in kept.values) o.productCode};
    return OfferingCatalog(
      surfaces: surfaces,
      platforms: platforms,
      hosts: hosts,
      products: Map.unmodifiable({
        for (final p in products.values)
          if (productCodes.contains(p.code)) p.code: p,
      }),
      offerings: Map.unmodifiable(kept),
      plans: Map.unmodifiable(keptPlans),
      resources: Map.unmodifiable(keptResources),
      hostKey: key,
    );
  }

  /// The host rule this catalog was narrowed to, if any.
  CatalogHost? get host => hostKey == null ? null : hosts[hostKey];

  bool knowsOffering(String code) => offerings.containsKey(code);

  bool knowsPlan(String code) => plans.containsKey(code);

  bool knowsResource(String key) => resources.containsKey(key);

  /// Offering codes [code] requires (`settings.requiresOfferings`).
  List<String> requiredOfferings(String code) =>
      offerings[code]?.requiresOfferings ?? const [];

  /// Offering codes in this catalog whose `settings.satisfiesOfferings`
  /// contains [code] (e.g. a retired offering that still counts as [code]).
  List<String> satisfiedBy(String code) => [
    for (final o in offerings.values)
      if (o.code != code && o.satisfiesOfferings.contains(code)) o.code,
  ];
}

/// One host rule from the export (`hosts.<key>`).
class CatalogHost {
  const CatalogHost({
    required this.surfaces,
    this.excludePlatforms = const [],
    this.licensedPlatforms,
  });

  final List<String> surfaces;
  final List<String> excludePlatforms;

  /// Device platforms the host licenses; null means all.
  final List<String>? licensedPlatforms;

  factory CatalogHost.fromJson(Map<String, dynamic> json) => CatalogHost(
    surfaces: _strings(json['surfaces'], 'hosts[].surfaces'),
    excludePlatforms: _strings(
      json['excludePlatforms'],
      'hosts[].excludePlatforms',
    ),
    licensedPlatforms: json['licensedPlatforms'] == null
        ? null
        : _strings(json['licensedPlatforms'], 'hosts[].licensedPlatforms'),
  );

  /// The host sells [offering]: a surface matches and the offering's
  /// platforms are not all excluded.
  bool sells(CatalogOffering offering) {
    if (!surfaces.any(offering.surfaces.contains)) return false;
    if (excludePlatforms.isEmpty || offering.platforms.isEmpty) return true;
    return !offering.platforms.every(excludePlatforms.contains);
  }

  /// True when the host licenses devices on [platform].
  bool licensesPlatform(String platform) =>
      licensedPlatforms == null || licensedPlatforms!.contains(platform);
}

class CatalogProduct {
  const CatalogProduct({
    required this.code,
    required this.displayName,
    this.description,
    this.isActive = true,
  });

  final String code;
  final String displayName;
  final String? description;
  final bool isActive;
}

class CatalogResource {
  const CatalogResource({
    required this.key,
    required this.productCode,
    required this.displayName,
    required this.unit,
  });

  final String key;
  final String productCode;
  final String displayName;
  final String unit;
}

class CatalogOffering {
  const CatalogOffering({
    required this.code,
    required this.productCode,
    required this.displayName,
    this.isActive = true,
    this.resources = const {},
    this.settings = const {},
  });

  final String code;
  final String productCode;
  final String displayName;
  final bool isActive;

  /// Resource key → amount one unit grants.
  final Map<String, num> resources;

  /// Offering settings as exported (seed camelCase), including tenant values.
  final Map<String, Object?> settings;

  List<String> get surfaces => _settingStrings('surfaces');
  List<String> get platforms => _settingStrings('platforms');
  List<String> get requiresOfferings => _settingStrings('requiresOfferings');
  List<String> get satisfiesOfferings => _settingStrings('satisfiesOfferings');

  List<String> _settingStrings(String key) {
    final raw = settings[key];
    if (raw is! List) return const [];
    return [
      for (final v in raw)
        if (v is String) v,
    ];
  }

  factory CatalogOffering.fromJson(
    String code,
    String productCode,
    Map<String, dynamic> json,
  ) {
    final resources = <String, num>{};
    _object(json['resources'] ?? const {}, 'offerings.$code.resources').forEach(
      (key, value) {
        if (value is! num) {
          throw FormatException(
            'offerings.$code.resources.$key must be a number',
          );
        }
        resources[key] = value;
      },
    );
    return CatalogOffering(
      code: code,
      productCode: productCode,
      displayName: _string(json['displayName']) ?? code,
      isActive: json['isActive'] != false,
      resources: Map.unmodifiable(resources),
      settings: Map.unmodifiable(
        _object(json['settings'] ?? const {}, 'offerings.$code.settings'),
      ),
    );
  }
}

class CatalogPricing {
  const CatalogPricing({required this.currency, required this.basePrice});

  final String currency;
  final num basePrice;
}

class CatalogPlan {
  const CatalogPlan({
    required this.code,
    required this.productCode,
    required this.displayName,
    this.description,
    this.isActive = true,
    this.comingSoon = false,
    this.trialDays = 0,
    this.offerings = const {},
    this.isBundle = false,
    this.isBase = false,
    this.isAddOn = false,
    this.pricings = const {},
  });

  final String code;
  final String productCode;
  final String displayName;
  final String? description;

  /// False for a plan kept for existing subscriptions but no longer sold.
  final bool isActive;
  final bool comingSoon;
  final int trialDays;

  /// Offering code → units in one plan.
  final Map<String, int> offerings;
  final bool isBundle;
  final bool isBase;
  final bool isAddOn;

  /// Billing interval (`monthly`, `quarterly`, `annual`) → list price.
  final Map<String, CatalogPricing> pricings;

  factory CatalogPlan.fromJson(
    String code,
    String productCode,
    Map<String, dynamic> json,
  ) {
    final offerings = <String, int>{};
    _object(json['offerings'] ?? const {}, 'plans.$code.offerings').forEach((
      key,
      value,
    ) {
      if (value is! num) {
        throw FormatException('plans.$code.offerings.$key must be a number');
      }
      offerings[key] = value.toInt();
    });
    final pricings = <String, CatalogPricing>{};
    _object(json['pricings'] ?? const {}, 'plans.$code.pricings').forEach((
      interval,
      value,
    ) {
      final row = _object(value, 'plans.$code.pricings.$interval');
      final currency = _string(row['currency']);
      final price = row['basePrice'];
      if (currency == null || price is! num) {
        throw FormatException(
          'plans.$code.pricings.$interval needs currency and basePrice',
        );
      }
      pricings[interval] = CatalogPricing(currency: currency, basePrice: price);
    });
    final trial = json['trialDays'];
    return CatalogPlan(
      code: code,
      productCode: productCode,
      displayName: _string(json['displayName']) ?? code,
      description: _string(json['description']),
      isActive: json['isActive'] != false,
      comingSoon: json['comingSoon'] == true,
      trialDays: trial is num ? trial.toInt() : 0,
      offerings: Map.unmodifiable(offerings),
      isBundle: json['isBundle'] == true,
      isBase: json['isBase'] == true,
      isAddOn: json['isAddOn'] == true,
      pricings: Map.unmodifiable(pricings),
    );
  }
}

Map<String, dynamic> _object(Object? raw, String label) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  throw FormatException('catalog $label must be an object');
}

List<String> _strings(Object? raw, String label) {
  if (raw == null) return const [];
  if (raw is! List) {
    throw FormatException('catalog $label must be an array of strings');
  }
  return List.unmodifiable([
    for (final v in raw)
      if (v is String)
        v
      else
        throw FormatException('catalog $label must be an array of strings'),
  ]);
}

String? _string(Object? raw) => raw is String && raw.isNotEmpty ? raw : null;
