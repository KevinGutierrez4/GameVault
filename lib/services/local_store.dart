import 'package:hive_ce/hive.dart';

/// Lightweight local persistence for cart state and profile fallback data.
class LocalStore {
  Box<dynamic> get _box => Hive.box<dynamic>('gamevault_local');
  static const _cartKey = 'cart.v1';
  String _avatarKey(String userId) => 'gamevault.avatar.v1.$userId';
  String _libraryKey(String userId) => 'gamevault.library.v1.$userId';

  Future<Map<String, int>> readCart() async {
    final decoded = _box.get(_cartKey);
    if (decoded is! Map) return {};
    return decoded.map<String, int>(
      (key, value) => MapEntry(
        key.toString(),
        value is num && value.toInt() > 0 ? value.toInt() : 1,
      ),
    );
  }

  Future<void> saveCart(Map<String, int> cart) =>
      _box.put(_cartKey, Map<String, int>.from(cart));

  Future<Map<String, Map<String, dynamic>>> readLibrary(String userId) async {
    final decoded = _box.get(_libraryKey(userId));
    if (decoded is! Map) return {};
    return decoded.map<String, Map<String, dynamic>>((key, value) {
      final row = value is Map
          ? Map<String, dynamic>.from(value)
          : <String, dynamic>{};
      return MapEntry(key.toString(), row);
    });
  }

  Future<void> saveLibrary(
    String userId,
    Map<String, Map<String, dynamic>> library,
  ) => _box.put(_libraryKey(userId), library);

  Future<String?> readAvatarUrl(String userId) async =>
      _box.get(_avatarKey(userId)) as String?;

  Future<void> saveAvatarUrl(String userId, String? url) async {
    if (url == null || url.isEmpty) {
      await _box.delete(_avatarKey(userId));
    } else {
      await _box.put(_avatarKey(userId), url);
    }
  }
}
