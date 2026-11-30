import '../catalog/offering_catalog.dart';
import '../session/license_poll.dart';

/// Build-time configuration for using-party billing integration.
///
/// Host apps map dart-defines / env into this object, then call
/// [BillingSdk.configureFrom]. Construct `BillingAuthClient.fromConfig`
/// (package `two_key_dart_auth`) only
/// when the host performs billing-profile SSO; using-party apps that paste an
/// offline license JWT SHOULD omit [deepLinkScheme].
class BillingSdkConfig {
  const BillingSdkConfig({
    required this.apiBaseUrl,
    required this.storagePrefix,
    this.deepLinkScheme = '',
    this.publicKeyPem,
    this.publicKeyAsset,
    this.portalBaseUrl,
    this.shopPath = '/shop',
    this.licensePollInterval = defaultLicensePollInterval,
    this.catalog,
  });

  /// Billing server origin (e.g. `https://billing.example.com`).
  /// Trailing `/api/v1` is normalized away.
  final String apiBaseUrl;

  /// App deep-link scheme for social OAuth callbacks (e.g. `myapp`).
  ///
  /// Empty when the host does not run Better Auth / profile SSO.
  /// `BillingAuthClient` (package `two_key_dart_auth`) requires a non-empty value.
  final String deepLinkScheme;

  /// Single namespace for auth cookie storage and session keys.
  ///
  /// Must be the same value used for [SecureBillingAuthStorage] and
  /// [SecureBillingSessionStore].
  final String storagePrefix;

  /// EC public key PEM (ES256) for license JWT verification.
  final String? publicKeyPem;

  /// Flutter asset path for the license public key (alternative to [publicKeyPem]).
  final String? publicKeyAsset;

  /// Portal / shop web origin. Defaults to [apiBaseUrl] when null/empty.
  final String? portalBaseUrl;

  /// Marketplace path appended to the portal origin (default `/shop`).
  final String shopPath;

  /// Background license poll interval (default 6 hours).
  final Duration licensePollInterval;

  /// Host catalog bundled at build time (billing catalog export), usually
  /// narrowed with [OfferingCatalog.forHost]. [BillingSdk.licenseProcessor]
  /// uses it to drop codes this host does not know. When null, every code on
  /// the license counts.
  final OfferingCatalog? catalog;

  /// Resolved portal origin (explicit [portalBaseUrl] or [apiBaseUrl]).
  String get resolvedPortalBaseUrl {
    final portal = portalBaseUrl?.trim() ?? '';
    if (portal.isNotEmpty) return portal;
    return apiBaseUrl;
  }
}
