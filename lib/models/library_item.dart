import 'game.dart';

const libraryStatuses = <String>[
  'Quiero jugar',
  'Jugando',
  'Completado',
  'En pausa',
];

class LibraryItem {
  const LibraryItem({required this.game, required this.status, this.updatedAt});

  final Game game;
  final String status;
  final DateTime? updatedAt;

  Map<String, dynamic> toMap() => {
    'game': game.toMap(),
    'status': status,
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory LibraryItem.fromMap(String id, Map<String, dynamic> data) {
    final gameData = data['game'];
    return LibraryItem(
      game: gameData is Map
          ? Game.fromMap(id, Map<String, dynamic>.from(gameData))
          : Game.fromMap(id, data),
      status: libraryStatuses.contains(data['status'])
          ? data['status'] as String
          : libraryStatuses.first,
      updatedAt: DateTime.tryParse(data['updatedAt']?.toString() ?? ''),
    );
  }
}
