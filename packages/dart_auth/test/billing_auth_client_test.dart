import 'package:flutter_test/flutter_test.dart';
import 'package:two_key_dart_auth/two_key_dart_auth.dart';
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';

void main() {
  test('BillingAuthClient.fromConfig rejects empty deepLinkScheme', () {
    expect(
      () => BillingAuthClient.fromConfig(
        const BillingSdkConfig(
          apiBaseUrl: 'https://billing.example.com',
          storagePrefix: 'test',
        ),
        storage: _MemoryAuthStorage(),
      ),
      throwsA(isA<ArgumentError>()),
    );
  });
}

class _MemoryAuthStorage implements BillingAuthStorage {
  final Map<String, String> _items = {};

  @override
  Future<String?> getItem(String key) async => _items[key];

  @override
  Future<void> setItem(String key, String value) async => _items[key] = value;

  @override
  Future<void> removeItem(String key) async {
    _items.remove(key);
  }
}
