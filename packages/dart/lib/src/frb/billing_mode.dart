/// Billing connectivity mode for [BillingSession].
///
/// Hosts set this instead of inventing parallel online/offline
/// flags. Auth session polling is controlled separately via
/// `BillingAuthClient.setOnline` in package `two_key_dart_auth`.
enum BillingMode {
  /// Restore / verify cached license JWT only (no license HTTP).
  offline,

  /// Allow bootstrap + license sync (+ optional poll while the license has subscriptions).
  online,
}
