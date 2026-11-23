import 'jwt_payload_keys.dart';

/// Paying party (account that pays) from license `paying_party`.
class PayingParty {
  const PayingParty({
    required this.id,
    required this.billingEmail,
    this.organizationName = '',
  });

  final String id;
  final String billingEmail;
  final String organizationName;

  factory PayingParty.fromJson(Map<String, dynamic> json) {
    final id = idString(json['id']);
    final billingEmail = json['billing_email'];
    if (id == null) {
      throw const FormatException('paying_party.id required.');
    }
    if (billingEmail is! String) {
      throw const FormatException('paying_party.billing_email required.');
    }
    final org = json['organization_name'];
    return PayingParty(
      id: id,
      billingEmail: billingEmail,
      organizationName: org is String ? org : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PayingParty &&
          id == other.id &&
          billingEmail == other.billingEmail &&
          organizationName == other.organizationName;

  @override
  int get hashCode => Object.hash(id, billingEmail, organizationName);
}

/// Person holding the seat(s), from license `using_party`.
class LicenseUsingParty {
  const LicenseUsingParty({
    required this.identityProvider,
    required this.identitySubject,
    this.memberId,
    this.email,
  });

  final String identityProvider;
  final String identitySubject;

  /// Organization membership this license belongs to. Absent on an
  /// identity-wide snapshot.
  final String? memberId;
  final String? email;

  factory LicenseUsingParty.fromJson(Map<String, dynamic> json) {
    final provider = json['identity_provider'];
    final subject = json['identity_subject'];
    if (provider is! String || provider.isEmpty) {
      throw const FormatException('using_party.identity_provider required.');
    }
    if (subject is! String || subject.isEmpty) {
      throw const FormatException('using_party.identity_subject required.');
    }
    final memberId = idString(json['member_id']);
    final email = json['email'];
    return LicenseUsingParty(
      identityProvider: provider,
      identitySubject: subject,
      memberId: memberId,
      email: email is String && email.isNotEmpty ? email : null,
    );
  }
}

/// A device the license covers, from license `devices[]`.
class LicenseDeviceClaim {
  const LicenseDeviceClaim({
    required this.ski,
    required this.deviceId,
    this.platform,
    this.friendlyName,
  });

  final String ski;
  final String deviceId;
  final String? platform;
  final String? friendlyName;

  factory LicenseDeviceClaim.fromJson(Map<String, dynamic> json) {
    final ski = json['ski'];
    if (ski is! String || ski.isEmpty) {
      throw const FormatException('devices[].ski required.');
    }
    final deviceId = idString(json['device_id']);
    final platform = json['platform'];
    final friendly = json['friendly_name'];
    return LicenseDeviceClaim(
      ski: ski,
      deviceId: deviceId ?? '',
      platform: platform is String && platform.isNotEmpty ? platform : null,
      friendlyName: friendly is String && friendly.trim().isNotEmpty
          ? friendly.trim()
          : null,
    );
  }
}
