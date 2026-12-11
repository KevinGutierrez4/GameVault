class GamingGame {
  const GamingGame({
    required this.id,
    required this.slug,
    required this.title,
    required this.release,
    required this.image,
    required this.url,
    this.releaseIso,
    this.description = '',
    this.rating = 0,
    this.genres = const [],
    this.platforms = const [],
  });
  final int id;
  final String slug, title, release, image, url;
  final String? releaseIso;
  final String description;
  final double rating;
  final List<String> genres, platforms;

  factory GamingGame.fromJson(Map<String, dynamic> json) => GamingGame(
    id: json['id'] is num
        ? (json['id'] as num).toInt()
        : _stableId(json['id']?.toString() ?? json['slug']?.toString() ?? ''),
    slug: json['slug'] as String? ?? '',
    title: json['title'] as String? ?? 'Videojuego',
    release: json['release'] as String? ?? 'Fecha por anunciar',
    releaseIso: json['releaseIso'] as String?,
    description: json['description'] as String? ?? '',
    image: json['image'] as String? ?? '',
    url: json['url'] as String? ?? '',
    rating: (json['rating'] as num?)?.toDouble() ?? 0,
    genres: (json['genres'] as List? ?? const []).whereType<String>().toList(),
    platforms: (json['platforms'] as List? ?? const [])
        .whereType<String>()
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'slug': slug,
    'title': title,
    'release': release,
    'releaseIso': releaseIso,
    'description': description,
    'image': image,
    'url': url,
    'rating': rating,
    'genres': genres,
    'platforms': platforms,
  };

  Map<String, dynamic> toGameMap() => {
    'title': title,
    'genre': genres.take(2).join(' · ').ifEmpty('Videojuego'),
    'platform': platforms
        .take(3)
        .join(' · ')
        .ifEmpty('Plataformas no verificadas'),
    'price': 0,
    'rating': rating,
    'description': description.isEmpty
        ? 'Abre la ficha para consultar información del juego.'
        : description,
    'color': 0xFF5438B8,
    'icon': 0xE3B,
    'badge': null,
    'imageUrl': image,
    'priceLabel': release,
    'releaseDate': release,
    'releaseDateIso': releaseIso,
    'slug': slug,
  };
}

int _stableId(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

class GamingNews {
  const GamingNews({
    required this.id,
    required this.title,
    required this.summary,
    required this.source,
    required this.date,
    required this.url,
    this.image = '',
  });
  final String id, title, summary, source, url, image;
  final DateTime date;
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'summary': summary,
    'source': source,
    'date': date.toIso8601String(),
    'url': url,
    'image': image,
  };
  factory GamingNews.fromJson(Map<String, dynamic> json) => GamingNews(
    id: json['id']?.toString() ?? '',
    title: json['title'] as String? ?? 'Noticias gaming',
    summary: json['summary'] as String? ?? '',
    source: json['source'] as String? ?? 'Gaming',
    date:
        DateTime.tryParse(json['date'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
    url: json['url'] as String? ?? '',
    image: json['image'] as String? ?? '',
  );
}

class GamingNewsArticle {
  const GamingNewsArticle({
    required this.title,
    required this.summary,
    required this.source,
    required this.date,
    required this.url,
    this.image = '',
    this.author = '',
    this.keyPoints = const [],
    this.articleText = '',
    this.isFallback = false,
  });

  final String title, summary, source, url, image, author, articleText;
  final DateTime date;
  final List<String> keyPoints;
  final bool isFallback;

  factory GamingNewsArticle.fromJson(Map<String, dynamic> json) =>
      GamingNewsArticle(
        title: json['title'] as String? ?? 'Noticia gaming',
        summary: json['summary'] as String? ?? '',
        source: json['source'] as String? ?? 'Medio gaming',
        date:
            DateTime.tryParse(json['date'] as String? ?? '')?.toLocal() ??
            DateTime.now(),
        url: json['url'] as String? ?? '',
        image: json['image'] as String? ?? '',
        author: json['author'] as String? ?? '',
        keyPoints: (json['keyPoints'] as List? ?? const [])
            .whereType<String>()
            .toList(),
        articleText: json['articleText'] as String? ?? '',
        isFallback: json['isFallback'] as bool? ?? false,
      );

  factory GamingNewsArticle.fromFeed(GamingNews item) => GamingNewsArticle(
    title: item.title,
    summary: item.summary.isNotEmpty ? item.summary : 'No se pudo conectar con el servicio de resúmenes. Abre la noticia original para consultar todos los detalles.',
    source: item.source,
    date: item.date,
    url: item.url,
    image: item.image,
    isFallback: true,
  );
}

class VideoGameDetails {
  const VideoGameDetails({
    required this.title,
    required this.description,
    required this.image,
    required this.release,
    required this.genres,
    required this.platforms,
    required this.rating,
    required this.url,
    this.developer = '',
    this.publisher = '',
    this.screenshots = const [],
    this.trailerUrl = '',
    this.similarGames = const [],
  });
  final String title, description, image, release, url;
  final String developer, publisher, trailerUrl;
  final List<String> genres, platforms;
  final List<String> screenshots, similarGames;
  final double rating;
  factory VideoGameDetails.fromJson(Map<String, dynamic> json) =>
      VideoGameDetails(
        title: json['title'] as String? ?? 'Videojuego',
        description: json['description'] as String? ?? '',
        image: json['image'] as String? ?? '',
        release: json['release'] as String? ?? 'Por anunciar',
        genres: json['genres'] is List
            ? (json['genres'] as List).whereType<String>().toList()
            : (json['genre'] as String? ?? '')
                  .split(' · ')
                  .where((value) => value.isNotEmpty)
                  .toList(),
        platforms: (json['platforms'] as List? ?? const [])
            .whereType<String>()
            .toList(),
        rating: (json['rating'] as num?)?.toDouble() ?? 0,
        url: json['url'] as String? ?? '',
        developer: json['developer'] as String? ?? '',
        publisher: json['publisher'] as String? ?? '',
        screenshots: (json['screenshots'] as List? ?? const [])
            .whereType<String>()
            .toList(),
        trailerUrl: json['trailerUrl'] as String? ?? '',
        similarGames: (json['similarGames'] as List? ?? const [])
            .whereType<String>()
            .toList(),
      );
}

class GamingPage {
  const GamingPage({
    required this.games,
    required this.total,
    required this.page,
    required this.updatedAt,
    this.source = '',
  });
  final List<GamingGame> games;
  final int total, page;
  final DateTime updatedAt;
  final String source;
  factory GamingPage.fromJson(Map<String, dynamic> json) => GamingPage(
    games: (json['games'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => GamingGame.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    total: (json['total'] as num?)?.toInt() ?? 0,
    page: (json['page'] as num?)?.toInt() ?? 1,
    updatedAt:
        DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
    source: json['source'] as String? ?? '',
  );
}
