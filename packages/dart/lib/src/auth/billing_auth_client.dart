import 'package:better_auth/better_auth.dart' as ba;
import 'package:http/http.dart' as http;

import '../api/billing_api_client.dart';
import '../config/billing_sdk_config.dart';
import '../session/license_entitlements.dart';
import '../logging/sdk_logger.dart';
import 'billing_api_token_mint.dart';
import 'billing_auth_discovery.dart';
import 'billing_auth_exception.dart';
import 'billing_auth_session.dart';
import 'billing_auth_storage.dart';
import 'billing_auth_tokens.dart';
import 'billing_portal_urls.dart';
import 'org_roster.dart';

/// Adapts [BillingAuthStorage] to Better Auth's internal [ba.AuthStorage].
class _BetterAuthStorageAdapter implements ba.AuthStorage {
  _BetterAuthStorageAdapter(this._inner);

  final BillingAuthStorage _inner;

  @override
  Future<String?> getItem(String key) => _inner.getItem(key);

  @override
  Future<void> setItem(String key, String value) =>
      _inner.setItem(key, value);

  @override
  Future<void> removeItem(String key) => _inner.removeItem(key);
}

/// Billing auth client — Better Auth Flutter SDK against the billing server.
///
/// Host apps depend only on this facade (and other `billing_dart_sdk` types).
/// Better Auth stays an internal SDK dependency and is not re-exported.
///
/// - **Identity:** social / email sign-in
/// - **Billing API:** `GET /api/auth/token` after session (JWT plugin)
/// - **Portal:** one-time-token session handoff to the billing portal
class BillingAuthClient {
  BillingAuthClient({
    required String billingBaseUrl,
    required String deepLinkScheme,
    required BillingAuthStorage storage,
    required this.storagePrefix,
    AuthSessionLauncher? sessionLauncher,
    http.Client? httpClient,
    bool nativeSignIn = false,
  })  : _origin = normalizeBillingApiBaseUrl(billingBaseUrl),
        _storage = storage,
        deepLinkScheme = deepLinkScheme.trim() {
    if (this.deepLinkScheme.isEmpty) {
      throw ArgumentError.value(
        deepLinkScheme,
        'deepLinkScheme',
        'BillingAuthClient requires a non-empty deep-link scheme. '
        'Offline license hosts must not construct BillingAuthClient.',
      );
    }
    if (storagePrefix.trim().isEmpty) {
      throw ArgumentError.value(
        storagePrefix,
        'storagePrefix',
        'Must be a non-empty namespace shared with SecureBillingAuthStorage.',
      );
    }
    final base = _origin.endsWith('/') ? _origin : '$_origin/';
    _authClient = ba.createAuthClient(
      baseUrl: base,
      basePath: '/api/auth',
      plugin: ba.flutterClient(
        ba.FlutterClientOptions(
          scheme: this.deepLinkScheme,
          storage: _BetterAuthStorageAdapter(storage),
          storagePrefix: storagePrefix,
          sessionLauncher: sessionLauncher,
          // Browser opens GET /api/auth/native/sign-in/social (no provider login
          // URL in our link, which Chrome's phishing check flags). Needs a
          // billing server with @2key/auth-native that has that endpoint.
          nativeSignIn: nativeSignIn,
        ),
      ),
      httpClient: httpClient,
      sessionOptions: const ba.SessionOptions(
        refetchInterval: defaultLicensePollInterval,
        refetchOnAppResume: true,
      ),
    );
    _tokenMint = BillingApiTokenMint(
      authBaseUrl: authBaseUrl,
      httpClient: httpClient,
    );
  }

  /// Builds a client from [BillingSdkConfig].
  ///
  /// When [storage] is omitted, uses [SecureBillingAuthStorage] with
  /// [BillingSdkConfig.storagePrefix].
  factory BillingAuthClient.fromConfig(
    BillingSdkConfig config, {
    BillingAuthStorage? storage,
    AuthSessionLauncher? sessionLauncher,
  }) {
    return BillingAuthClient(
      billingBaseUrl: config.apiBaseUrl,
      deepLinkScheme: config.deepLinkScheme,
      storagePrefix: config.storagePrefix,
      storage: storage ??
          SecureBillingAuthStorage(storagePrefix: config.storagePrefix),
      sessionLauncher: sessionLauncher,
    );
  }

  final String _origin;
  final BillingAuthStorage _storage;
  final String storagePrefix;
  final String deepLinkScheme;
  late final ba.AuthClient _authClient;
  late final BillingApiTokenMint _tokenMint;

  String get authBaseUrl {
    final base = _origin.endsWith('/') ? _origin : '$_origin/';
    return '${base}api/auth';
  }

  /// Enables or disables Better Auth's built-in session polling.
  ///
  /// Default refetch interval is [defaultLicensePollInterval] (6 hours).
  /// Host apps that refresh the session explicitly (app resume, sign-in, token
  /// refresh) should call `setOnline(false)` after construction.
  void setOnline(bool value) => _authClient.setOnline(value);

  /// Call when the app returns to the foreground (session refresh).
  void onAppResumed() => _authClient.onAppResumed();

  // ---------------------------------------------------------------------------
  // Identity & session
  // ---------------------------------------------------------------------------

  Future<void> signUpEmail({
    required String email,
    required String password,
    required String name,
  }) async {
    final result = await _authClient.signUpEmail(
      email: email,
      password: password,
      name: name,
    );
    _throwOnError(result.error, 'Sign up failed');
  }

  Future<void> signInEmail({
    required String email,
    required String password,
  }) async {
    final result = await _authClient.signInEmail(
      email: email,
      password: password,
    );
    _throwOnError(result.error, 'Sign in failed');
  }

  Future<void> signInSocial({
    required String provider,
    String? callbackURL,
  }) async {
    final result = await _authClient.signInSocial(
      provider: provider,
      callbackURL: callbackURL ?? '$deepLinkScheme://auth/callback',
    );
    _throwOnError(result.error, 'Social sign-in failed');
  }

  Future<BillingAuthSession?> getSession() async {
    final result = await _authClient.getSession();
    _throwOnError(result.error, 'Could not load session');
    final data = result.data;
    if (data == null) return null;
    final user = data.user;
    return BillingAuthSession(
      user: BillingAuthSessionUser(
        id: user.id,
        email: user.email.isEmpty ? null : user.email,
        name: user.name.isEmpty ? null : user.name,
        image: user.image,
        emailVerified: user.emailVerified,
      ),
    );
  }

  Future<void> signOut() async {
    final result = await _authClient.signOut();
    _throwOnError(result.error, 'Sign out failed');
  }

  /// Clears persisted auth cookies/session cache on this device.
  ///
  /// Better Auth blanks its keys to `{}`; they are removed so nothing of the
  /// session is left in storage. Key names follow Better Auth's flutter
  /// plugin (`<prefix>_cookie`, `<prefix>_session_data`).
  Future<void> clearLocalAuthSession() async {
    await _authClient.plugin?.clearSessionCache();
    await _storage.removeItem('${storagePrefix}_cookie');
    await _storage.removeItem('${storagePrefix}_session_data');
  }

  Future<String> getSessionCookie() => _authClient.getCookie();

  // ---------------------------------------------------------------------------
  // Discovery — login UI bootstrap
  // ---------------------------------------------------------------------------

  /// Enabled login methods from `GET /api/auth/.well-known/oauth-providers`.
  Future<BillingOAuthProvidersDocument> fetchOAuthProviders() async {
    final result = await _authClient.getJson('/.well-known/oauth-providers');
    _throwOnError(result.error, 'Could not load auth providers');
    return BillingOAuthProvidersDocument.fromJson(result.data ?? {});
  }

  /// Login discovery — oauth-providers only (no OIDC metadata on billing).
  Future<BillingAuthDiscovery> discover() => fetchOAuthProviders();

  // ---------------------------------------------------------------------------
  // Billing API JWTs — JWT plugin (`GET /api/auth/token`)
  // ---------------------------------------------------------------------------

  /// Mints a billing API JWT from the current Better Auth session.
  ///
  /// Using-party hosts (secMail, Outlook): unbound sessions auto-bind personal
  /// slug `me`. Paying-party portal still asks for a slug before minting.
  Future<BillingAuthTokens> acquireApiToken() async {
    final cookie = await getSessionCookie();
    return _tokenMint.mintUsingPartyFromSessionCookie(cookie);
  }

  /// Re-mints the billing API JWT when the session is still valid.
  Future<BillingAuthTokens> refreshApiToken() => acquireApiToken();

  /// Binds the current session to an organization slug (`me` by default).
  /// Paying-party UIs call this with a company slug. Using-party mint already
  /// binds `me` inside [acquireApiToken] when the session is unbound.
  /// Members of the bound org (`GET /organization/list-members`).
  Future<List<OrgMember>> listOrganizationMembers() async {
    final result = await _authClient.getJson(
      '/organization/list-members',
      query: {'limit': '100'},
    );
    _throwOnError(result.error, 'Could not list organization members');
    return parseOrgMembers(result.data);
  }

  /// Pending invites (`GET /organization/get-full-organization`).
  Future<List<OrgInvitation>> listOrganizationInvitations() async {
    final result =
        await _authClient.getJson('/organization/get-full-organization');
    _throwOnError(result.error, 'Could not list invitations');
    return parseOrgInvitations(result.data);
  }

  /// Invite [email] as `admin` or `member`. Does not open a browser.
  Future<void> inviteOrganizationMember({
    required String email,
    String role = 'member',
  }) async {
    final result = await _authClient.postJson('/organization/invite-member', {
      'email': email.trim().toLowerCase(),
      'role': role.trim().toLowerCase(),
    });
    _throwOnError(result.error, 'Could not invite member');
  }

  Future<void> updateOrganizationMemberRole({
    required String memberId,
    required String role,
  }) async {
    final result =
        await _authClient.postJson('/organization/update-member-role', {
      'memberId': memberId,
      'role': role.trim().toLowerCase(),
    });
    _throwOnError(result.error, 'Could not update member role');
  }

  Future<void> removeOrganizationMember({required String memberIdOrEmail}) async {
    final result = await _authClient.postJson('/organization/remove-member', {
      'memberIdOrEmail': memberIdOrEmail.trim(),
    }, refreshSession: true);
    _throwOnError(result.error, 'Could not remove member');
  }

  /// Create an organization owned by the signed-in user
  /// (`POST /organization/create`). Billing canonicalizes [slug] (lowercase,
  /// spaces to hyphens) and derives the permanent organization id from it.
  /// Returns the stored slug. Bind it with [bindOrganization] afterwards.
  Future<String> createOrganization({
    required String name,
    required String slug,
  }) async {
    final result = await _authClient.postJson('/organization/create', {
      'name': name.trim(),
      'slug': slug.trim(),
    });
    _throwOnError(result.error, 'Could not create the organization');
    final stored = result.data?['slug'];
    return stored is String && stored.isNotEmpty ? stored : slug.trim();
  }

  Future<({String organizationId, String slug, String name, String role})>
      bindOrganization({String slug = 'me'}) async {
    final cookie = await getSessionCookie();
    return _tokenMint.bindFromSessionCookie(cookie, slug: slug);
  }

  // ---------------------------------------------------------------------------
  // Portal session handoff (Flutter → browser)
  // ---------------------------------------------------------------------------

  Future<Uri> createPortalHandoffUrl({
    required String portalBaseUrl,
    String? redirectPath,
    String shopPath = '/shop',
    String? orgSlug,
  }) async {
    final portalUrls = BillingPortalUrls(
      portalBaseUrl: portalBaseUrl,
      shopPath: shopPath,
    );
    final target = portalUrls.sessionHandoff(
      redirectPath: redirectPath,
      orgSlug: orgSlug,
    );
    final result = await _authClient.createSessionHandoffUrl(
      targetUrl: target.toString(),
    );
    if (result.error != null) {
      throw BillingAuthException(
        result.error?.message ?? 'Session handoff failed',
      );
    }
    final url = result.data;
    if (url == null) {
      throw const BillingAuthException(
        'Session handoff URL was not returned by the auth server.',
      );
    }
    BillingSdkLogger.info('BillingAuthClient: portal handoff URL ready');
    return url;
  }

  Future<void> dispose() async {
    _tokenMint.close();
    await _authClient.dispose();
  }

  void _throwOnError(ba.AuthError? error, String fallback) {
    if (error == null) return;
    throw BillingAuthException(
      error.message.isNotEmpty ? error.message : fallback,
      statusCode: error.status,
    );
  }
}
