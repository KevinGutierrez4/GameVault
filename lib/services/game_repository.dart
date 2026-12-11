import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/game.dart';
import '../models/gaming_content.dart';
import '../models/library_item.dart';

class ReleaseCalendarCache {
  const ReleaseCalendarCache({
    required this.games,
    required this.updatedAt,
    this.source = 'Firestore',
  });

  final List<GamingGame> games;
  final DateTime? updatedAt;
  final String source;
}

abstract interface class GameRepository {
  Future<List<Game>> fetchGames();
  Future<List<LibraryItem>> fetchLibrary(String userId);
  Future<void> saveLibraryItem(String userId, LibraryItem item);
  Future<void> removeLibraryItem(String userId, String gameId);
  Future<ReleaseCalendarCache> fetchReleaseCalendar();
  Future<void> saveReleaseCalendar(
    List<GamingGame> games, {
    required DateTime updatedAt,
    required String source,
  });
  Future<String?> loadAvatarUrl(String userId);
  Future<void> saveAvatarUrl({required String userId, required String url});
  Future<void> saveOrder({
    required String email,
    required String userId,
    required List<Game> games,
    required double total,
  });
}

class DemoGameRepository implements GameRepository {
  @override
  Future<List<LibraryItem>> fetchLibrary(String userId) async => [];

  @override
  Future<void> saveLibraryItem(String userId, LibraryItem item) async {}

  @override
  Future<void> removeLibraryItem(String userId, String gameId) async {}

  @override
  Future<ReleaseCalendarCache> fetchReleaseCalendar() async =>
      const ReleaseCalendarCache(games: [], updatedAt: null);

  @override
  Future<void> saveReleaseCalendar(
    List<GamingGame> games, {
    required DateTime updatedAt,
    required String source,
  }) async {}

  @override
  Future<List<Game>> fetchGames() async => demoGames;

  @override
  Future<String?> loadAvatarUrl(String userId) async => null;

  @override
  Future<void> saveAvatarUrl({
    required String userId,
    required String url,
  }) async {}

  @override
  Future<void> saveOrder({
    required String email,
    required String userId,
    required List<Game> games,
    required double total,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}

class FirestoreGameRepository implements GameRepository {
  FirestoreGameRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _releaseCalendar =>
      _db.collection('releaseCalendar');

  CollectionReference<Map<String, dynamic>> _userLibrary(String userId) =>
      _db.collection('users').doc(userId).collection('library');

  @override
  Future<List<LibraryItem>> fetchLibrary(String userId) async {
    final snapshot = await _userLibrary(userId).get();
    return snapshot.docs
        .map((doc) => LibraryItem.fromMap(doc.id, doc.data()))
        .toList();
  }

  @override
  Future<void> saveLibraryItem(String userId, LibraryItem item) async {
    await _userLibrary(userId).doc(item.game.id).set({
      'game': item.game.toMap(),
      'status': item.status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> removeLibraryItem(String userId, String gameId) async {
    await _userLibrary(userId).doc(gameId).delete();
  }

  @override
  Future<ReleaseCalendarCache> fetchReleaseCalendar() async {
    final snapshot = await _releaseCalendar.get();
    final metadataDocs = snapshot.docs.where((doc) => doc.id == '_metadata');
    final metadata = metadataDocs.isEmpty ? null : metadataDocs.first.data();
    final timestamp = metadata?['updatedAt'];
    final updatedAt = timestamp is Timestamp ? timestamp.toDate() : null;
    final games =
        snapshot.docs
            .where((doc) => doc.id != '_metadata')
            .map((doc) => GamingGame.fromJson(doc.data()))
            .toList()
          ..sort(
            (a, b) => (a.releaseIso ?? '9999-12-31').compareTo(
              b.releaseIso ?? '9999-12-31',
            ),
          );
    return ReleaseCalendarCache(
      games: games,
      updatedAt: updatedAt,
      source: metadata?['source'] as String? ?? 'Firestore',
    );
  }

  @override
  Future<void> saveReleaseCalendar(
    List<GamingGame> games, {
    required DateTime updatedAt,
    required String source,
  }) async {
    final collection = _releaseCalendar;
    final existing = await collection.get();
    final ids = games.map((game) => game.id.toString()).toSet();
    final stale = existing.docs
        .where((doc) => doc.id != '_metadata' && !ids.contains(doc.id))
        .toList();

    // Firestore limita cada batch a 500 operaciones. Se usa margen para que
    // la sincronización permita sumar metadatos y futuras operaciones.
    for (var start = 0; start < games.length; start += 400) {
      final batch = _db.batch();
      final end = start + 400 < games.length ? start + 400 : games.length;
      for (final game in games.sublist(start, end)) {
        batch.set(collection.doc(game.id.toString()), game.toJson());
      }
      await batch.commit();
    }

    for (var start = 0; start < stale.length; start += 400) {
      final batch = _db.batch();
      final end = start + 400 < stale.length ? start + 400 : stale.length;
      for (final doc in stale.sublist(start, end)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }

    await collection.doc('_metadata').set({
      'updatedAt': Timestamp.fromDate(updatedAt),
      'source': source,
      'count': games.length,
    });
  }

  @override
  Future<List<Game>> fetchGames() async {
    final snapshot = await _db.collection('games').get();
    return snapshot.docs
        .map((doc) => Game.fromMap(doc.id, doc.data()))
        .toList();
  }

  @override
  Future<String?> loadAvatarUrl(String userId) async {
    final snapshot = await _db.collection('users').doc(userId).get();
    return snapshot.data()?['avatarUrl'] as String?;
  }

  @override
  Future<void> saveAvatarUrl({
    required String userId,
    required String url,
  }) async {
    await _db.collection('users').doc(userId).set({
      'avatarUrl': url,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> saveOrder({
    required String email,
    required String userId,
    required List<Game> games,
    required double total,
  }) async {
    await _db.collection('orders').add({
      'email': email,
      'userId': userId,
      'items': games
          .map(
            (game) => {
              'gameId': game.id,
              'title': game.title,
              'price': game.price,
            },
          )
          .toList(),
      'total': total,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'simulado',
    });
  }
}
