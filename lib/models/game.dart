class Game {
  const Game({
    required this.id,
    required this.title,
    required this.genre,
    required this.platform,
    required this.price,
    required this.rating,
    required this.description,
    required this.color,
    required this.icon,
    this.badge,
    this.imageUrl,
    this.priceLabel,
    this.releaseDate,
    this.releaseDateIso,
    this.slug,
  });

  final String id;
  final String title;
  final String genre;
  final String platform;
  final double price;
  final double rating;
  final String description;
  final int color;
  final int icon;
  final String? badge;
  final String? imageUrl;
  final String? priceLabel;
  final String? releaseDate;
  final String? releaseDateIso;
  final String? slug;

  Map<String, dynamic> toAssistantContext() => {
    'title': title,
    'release': releaseDate ?? priceLabel ?? 'Fecha por anunciar',
    'platforms': platform == 'Plataformas no verificadas'
        ? const <String>[]
        : platform.split(' · '),
    'genres': genre.split(' · '),
    'rating': rating,
    if (slug != null) 'url': 'https://en.wikipedia.org/wiki/$slug',
  };

  factory Game.fromMap(String id, Map<String, dynamic> data) => Game(
    id: id,
    title: data['title'] as String? ?? 'Videojuego',
    genre: data['genre'] as String? ?? 'Aventura',
    platform: data['platform'] as String? ?? 'PC',
    price: (data['price'] as num?)?.toDouble() ?? 0,
    rating: (data['rating'] as num?)?.toDouble() ?? 4.5,
    description: data['description'] as String? ?? '',
    color: (data['color'] as num?)?.toInt() ?? 0xFF5438B8,
    icon: (data['icon'] as num?)?.toInt() ?? 0xE3B,
    badge: data['badge'] as String?,
    imageUrl: data['imageUrl'] as String?,
    priceLabel: data['priceLabel'] as String?,
    releaseDate: data['releaseDate'] as String?,
    releaseDateIso: data['releaseDateIso'] as String?,
    slug: data['slug'] as String?,
  );

  Map<String, dynamic> toMap() => {
    'title': title,
    'genre': genre,
    'platform': platform,
    'price': price,
    'rating': rating,
    'description': description,
    'color': color,
    'icon': icon,
    'badge': badge,
    'imageUrl': imageUrl,
    'priceLabel': priceLabel,
    'releaseDate': releaseDate,
    'releaseDateIso': releaseDateIso,
    'slug': slug,
  };
}

const demoGames = <Game>[
  Game(
    id: 'g1',
    title: 'Eclipse Protocol',
    genre: 'Acción',
    platform: 'PC · PS5',
    price: 59.99,
    rating: 4.9,
    description: 'En una ciudad al borde del colapso, cada decisión cambia el rumbo de tu misión. Explora, combate y descubre quién controla realmente la red.',
    color: 0xFF4C34A5,
    icon: 0xE1B,
    badge: 'MÁS VENDIDO',
  ),
  Game(
    id: 'g2',
    title: 'Neon Drift',
    genre: 'Carreras',
    platform: 'PC · Xbox',
    price: 39.99,
    rating: 4.8,
    description: 'Acelera por una metrópolis iluminada por neón y domina curvas imposibles en carreras nocturnas de alto riesgo.',
    color: 0xFF087F8C,
    icon: 0xE52,
    badge: 'NUEVO',
  ),
  Game(
    id: 'g3',
    title: 'Kingdoms of Ash',
    genre: 'RPG',
    platform: 'PC · PS5',
    price: 49.99,
    rating: 4.7,
    description: 'Forma alianzas, levanta un reino y enfrenta criaturas antiguas en una aventura de fantasía oscura.',
    color: 0xFF9A4B25,
    icon: 0xE3A,
  ),
  Game(
    id: 'g4',
    title: 'Starlight Frontier',
    genre: 'Aventura',
    platform: 'PC · Switch',
    price: 29.99,
    rating: 4.6,
    description: 'Viaja a planetas desconocidos, reúne recursos y encuentra un nuevo hogar entre las estrellas.',
    color: 0xFF31628F,
    icon: 0xE3D,
    badge: '−25%',
  ),
  Game(
    id: 'g5',
    title: 'Shadow Circuit',
    genre: 'Acción',
    platform: 'PC · Xbox',
    price: 34.99,
    rating: 4.5,
    description: 'Infiltra instalaciones corporativas con herramientas de sigilo, reflejos rápidos y estrategia.',
    color: 0xFF5B3D71,
    icon: 0xE3B,
  ),
  Game(
    id: 'g6',
    title: 'Wildwood Tales',
    genre: 'Aventura',
    platform: 'PC · Switch',
    price: 24.99,
    rating: 4.8,
    description: 'Una aventura acogedora por bosques encantados, pueblos tranquilos y secretos por descubrir.',
    color: 0xFF4E7852,
    icon: 0xE3A,
  ),
];
