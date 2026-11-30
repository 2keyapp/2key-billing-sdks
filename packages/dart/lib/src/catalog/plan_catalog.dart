import '../api/billing_api_client.dart';
import '../models/plan.dart';

/// Public plan listings grouped by billing interval for in-app catalog UI.
class PlanCatalog {
  const PlanCatalog({
    required this.monthly,
    this.quarterly = const [],
    required this.annual,
  });

  final List<Plan> monthly;
  final List<Plan> quarterly;
  final List<Plan> annual;

  List<Plan> get all => [...monthly, ...quarterly, ...annual];

  bool get isEmpty => monthly.isEmpty && quarterly.isEmpty && annual.isEmpty;

  /// The plan with [code], or null.
  Plan? byCode(String code) {
    for (final plan in all) {
      if (plan.code == code) return plan;
    }
    return null;
  }

  /// Loads public catalog plans grouped by billing interval (no auth).
  ///
  /// [surface] and [platform] are host tokens from the merchant's
  /// catalog.json; when set, only plans offered there are returned.
  static Future<PlanCatalog> load(
    BillingApiClient client, {
    String? productId,
    String? surface,
    String? platform,
    bool includeInactive = false,
  }) async {
    Future<List<Plan>> fetch(String interval) => client.fetchPlans(
          productId: productId,
          billingInterval: interval,
          surface: surface,
          platform: platform,
          includeInactive: includeInactive,
        );
    final results = await Future.wait([
      fetch(BillingInterval.monthly),
      fetch(BillingInterval.quarterly),
      fetch(BillingInterval.annual),
    ]);
    return PlanCatalog(
      monthly: results[0],
      quarterly: results[1],
      annual: results[2],
    );
  }
}
