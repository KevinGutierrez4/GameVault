import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/game.dart';

abstract interface class GameRepository {
  Future<List<Game>> fetchGames();
  Future<void> saveOrder({
    required String email,
    required String userId,
    required List<Game> games,
    required double total,
  });
}

class DemoGameRepository implements GameRepository {
  @override
  Future<List<Game>> fetchGames() async => demoGames;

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

  @override
  Future<List<Game>> fetchGames() async {
    final snapshot = await _db.collection('games').get();
    return snapshot.docs
        .map((doc) => Game.fromMap(doc.id, doc.data()))
        .toList();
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
