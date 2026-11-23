/// Helpers for reading license JWT claims (snake_case, as signed by billing).
library;

int? parseInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return null;
}

/// A non-empty id as a string. Billing ids may arrive as strings or numbers.
String? idString(dynamic v) {
  if (v is String) {
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
  if (v is num) return v.toString();
  return null;
}

DateTime dateTimeFromUnixSeconds(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

Map<String, dynamic>? asJsonObject(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return Map<String, dynamic>.from(v);
  return null;
}
