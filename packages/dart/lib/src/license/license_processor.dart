import '../catalog/offering_catalog.dart';
import '../models/billing_token_payload.dart';
import '../models/license_subscription.dart';

/// Sums and gates over a verified license (payload v4).
///
/// The server already multiplied every subscription's grants. This only adds
/// up the live subscriptions: status `active` or `trialing` and `validUntil`
/// after now. Ended subscriptions are not counted; the license stays usable.
///
/// With a [catalog], plan codes, offering codes and resource keys it does not
/// know are dropped (fail closed), and an offering whose
/// `settings.satisfiesOfferings` lists a code counts toward that code in
/// [offeringCount], [holds], [sources] and [expiryFor].
///
/// Results follow the [clock] on every call, so a long-running host sees a
/// subscription drop out when it ends.
class LicenseProcessor {
  LicenseProcessor(this.payload, {this.catalog, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final BillingTokenPayload payload;
  final OfferingCatalog? catalog;
  final DateTime Function() _clock;

  DateTime get now => _clock();

  /// Subscriptions counted now, in license order.
  List<LicenseSubscription> get liveSubscriptions {
    final at = now;
    return [
      for (final s in payload.subscriptions)
        if (s.isLiveAt(at)) s,
    ];
  }

  /// Plan code → Σ quantity over live subscriptions.
  Map<String, int> plans() {
    final out = <String, int>{};
    for (final s in liveSubscriptions) {
      if (!_knowsPlan(s.plan.code)) continue;
      out[s.plan.code] = (out[s.plan.code] ?? 0) + s.quantity;
    }
    return out;
  }

  /// Offering code → Σ granted units over live subscriptions.
  Map<String, int> offerings() {
    final out = <String, int>{};
    for (final s in liveSubscriptions) {
      _addGrants(out, s);
    }
    return out;
  }

  /// Resource key → Σ granted amount over live subscriptions.
  Map<String, num> resources() {
    final out = <String, num>{};
    for (final s in liveSubscriptions) {
      s.resources.forEach((key, amount) {
        if (!_knowsResource(key)) return;
        out[key] = (out[key] ?? 0) + amount;
      });
    }
    return out;
  }

  /// Units granted for [code], plus units of every offering the catalog says
  /// satisfies it.
  int offeringCount(String code) {
    final totals = offerings();
    var count = 0;
    for (final c in _countingCodes(code)) {
      count += totals[c] ?? 0;
    }
    return count;
  }

  /// Σ granted amount of resource [key] (0 when none).
  num resourceAmount(String key) => resources()[key] ?? 0;

  /// A live subscription is on plan [code].
  bool holdsPlan(String code) => (plans()[code] ?? 0) > 0;

  /// At least one unit of offering [code] (directly or through a satisfying
  /// offering).
  bool holds(String code) => offeringCount(code) >= 1;

  /// Live subscriptions granting [offeringCode] (directly or through a
  /// satisfying offering), in license order. Each carries `plan.code` and
  /// `plan.isBundle`, so a host can tell "through a bundle" from "bought on
  /// its own".
  List<LicenseSubscription> sources(String offeringCode) {
    final codes = _countingCodes(offeringCode);
    return [
      for (final s in liveSubscriptions)
        if (codes.any((c) => _knowsOffering(c) && (s.offerings[c] ?? 0) > 0)) s,
    ];
  }

  /// Latest `validUntil` among [sources] of [offeringCode]; null if none.
  DateTime? expiryFor(String offeringCode) {
    DateTime? latest;
    for (final s in sources(offeringCode)) {
      if (latest == null || s.validUntil.isAfter(latest)) latest = s.validUntil;
    }
    return latest;
  }

  void _addGrants(Map<String, int> out, LicenseSubscription s) {
    s.offerings.forEach((code, units) {
      if (!_knowsOffering(code)) return;
      out[code] = (out[code] ?? 0) + units;
    });
  }

  List<String> _countingCodes(String code) => [
    code,
    ...?catalog?.satisfiedBy(code),
  ];

  bool _knowsPlan(String code) => catalog?.knowsPlan(code) ?? true;

  bool _knowsOffering(String code) => catalog?.knowsOffering(code) ?? true;

  bool _knowsResource(String key) => catalog?.knowsResource(key) ?? true;
}
