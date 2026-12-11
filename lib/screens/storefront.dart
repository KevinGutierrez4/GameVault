import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/game.dart';
import '../models/gaming_content.dart';
import '../models/library_item.dart';
import '../services/auth_service.dart';
import '../services/game_repository.dart';
import '../services/gaming_data_service.dart';
import '../services/cloudinary_service.dart';
import '../services/local_store.dart';

const _ink = Color(0xFF0D0F17);
const _panel = Color(0xFF151823);
const _muted = Color(0xFF9298AA);
const _violet = Color(0xFF9A7BFF);
const _mint = Color(0xFF74E6C3);

class Storefront extends StatefulWidget {
  const Storefront({
    super.key,
    required this.authService,
    required this.gameRepository,
    required this.games,
    required this.gamingService,
  });
  final AuthService authService;
  final GameRepository gameRepository;
  final List<Game> games;
  final GamingDataService gamingService;

  @override
  State<Storefront> createState() => _StorefrontState();
}

class _StorefrontState extends State<Storefront> {
  int _tab = 0;
  DateTime? _releaseDay;
  int? _releaseMonthOffset;
  String _releasePlatform = 'Todas';
  bool _onlyFollowedUpcoming = false;
  String _newsQuery = '';
  String _newsCategory = 'Todas';
  String _libraryStatusFilter = 'Todos';
  String _query = '';
  final _searchController = TextEditingController();
  final _localStore = LocalStore();
  final _imagePicker = ImagePicker();
  final _cloudinary = CloudinaryService();
  final Map<String, int> _cart = {};
  bool _loading = false;
  bool _loadingGames = false;
  bool _loadingUpcoming = false;
  bool _loadingNews = false;
  bool _libraryLoading = false;
  String? _error;
  String? _email;
  String? _profileName;
  bool _savingProfile = false;
  String? _avatarUrl;
  bool _uploadingAvatar = false;
  String? _avatarError;
  DateTime? _gamesUpdatedAt;
  DateTime? _upcomingUpdatedAt;
  DateTime? _newsUpdatedAt;
  int _gamesTotal = 0;
  int _gamesPage = 1;
  int _upcomingTotal = 0;
  String _upcomingSource = 'Calendario Opera GX y fuentes gaming';
  List<Game> _games = [];
  List<Game> _upcoming = [];
  List<GamingNews> _news = [];
  final Map<String, LibraryItem> _library = {};
  Timer? _searchDebounce;
  Timer? _refreshTimer;
  int _upcomingRequest = 0;

  @override
  void initState() {
    super.initState();
    _games = widget.games;
    _email = widget.authService.currentEmail;
    _profileName =
        widget.authService.currentDisplayName ??
        widget.authService.currentEmail?.split('@').first;
    _restoreLocalState();
    _loadLibrary();
    if (_email != null) _loadAvatar();
    _refreshGames();
    _refreshUpcoming();
    _refreshNews();
    _refreshTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      _refreshGames();
      _refreshUpcoming();
      _refreshNews();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Game _toGame(GamingGame item) =>
      Game.fromMap('game_${item.id}', item.toGameMap());

  Future<void> _restoreLocalState() async {
    final savedCart = await _localStore.readCart();
    if (!mounted) return;
    setState(
      () => _cart
        ..clear()
        ..addAll(savedCart),
    );
  }

  Future<void> _loadLibrary() async {
    final userId = widget.authService.currentUserId ?? 'guest';
    if (mounted) setState(() => _libraryLoading = true);
    try {
      final local = await _localStore.readLibrary(userId);
      final merged = <String, LibraryItem>{
        for (final entry in local.entries)
          entry.key: LibraryItem.fromMap(entry.key, entry.value),
      };
      if (widget.authService.currentUserId case final cloudUserId?) {
        final cloudItems = await widget.gameRepository.fetchLibrary(
          cloudUserId,
        );
        for (final item in cloudItems) {
          merged[item.game.id] = item;
        }
        final cloudIds = cloudItems.map((item) => item.game.id).toSet();
        for (final item in merged.values) {
          if (!cloudIds.contains(item.game.id)) {
            await widget.gameRepository.saveLibraryItem(cloudUserId, item);
          }
        }
      }
      await _localStore.saveLibrary(
        userId,
        merged.map((id, item) => MapEntry(id, item.toMap())),
      );
      if (mounted) {
        setState(() {
          _library
            ..clear()
            ..addAll(merged);
          _libraryLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _libraryLoading = false);
    }
  }

  Future<void> _setLibraryStatus(Game game, String status) async {
    final item = LibraryItem(
      game: game,
      status: status,
      updatedAt: DateTime.now(),
    );
    setState(() => _library[game.id] = item);
    await _localStore.saveLibrary(
      widget.authService.currentUserId ?? 'guest',
      _library.map((id, value) => MapEntry(id, value.toMap())),
    );
    final userId = widget.authService.currentUserId;
    if (userId != null) {
      try {
        await widget.gameRepository.saveLibraryItem(userId, item);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Se guardó en este dispositivo: $error')),
          );
        }
      }
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Guardado en este dispositivo. Inicia sesión para sincronizar.',
          ),
        ),
      );
    }
  }

  Future<void> _toggleLibrary(Game game) async {
    if (_library.containsKey(game.id)) {
      await _removeLibraryItem(game.id);
    } else {
      await _setLibraryStatus(game, libraryStatuses.first);
    }
  }

  Future<void> _removeLibraryItem(String gameId) async {
    final removed = _library[gameId];
    setState(() => _library.remove(gameId));
    await _localStore.saveLibrary(
      widget.authService.currentUserId ?? 'guest',
      _library.map((id, item) => MapEntry(id, item.toMap())),
    );
    final userId = widget.authService.currentUserId;
    if (removed != null && userId != null) {
      try {
        await widget.gameRepository.removeLibraryItem(userId, gameId);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No se pudo quitar de Firestore.')),
          );
        }
      }
    }
  }

  int get _releaseRemindersCount => _watchSoonGames.length;

  List<Game> get _watchSoonGames {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = DateTime(today.year, today.month, today.day + 7);
    return _upcoming.where((game) {
      final date = DateTime.tryParse(game.releaseDateIso ?? '');
      return _library.containsKey(game.id) &&
          date != null &&
          !date.isBefore(start) &&
          !date.isAfter(end);
    }).toList();
  }

  Future<void> _refreshGames({bool append = false}) async {
    if (mounted)
      setState(() {
        _loadingGames = true;
        if (!append) _error = null;
      });
    try {
      List<Game> cloudGames = [];
      if (widget.gameRepository is FirestoreGameRepository) {
        try {
          cloudGames = await widget.gameRepository.fetchGames();
        } catch (_) {
          // The public gaming catalog remains usable if Firestore is offline.
        }
      }
      final page = await widget.gamingService.getGames(
        query: _query,
        page: append ? _gamesPage + 1 : 1,
      );
      if (!mounted) return;
      final apiGames = page.games.map(_toGame).toList();
      final items = cloudGames.isEmpty
          ? apiGames
          : [
              ...cloudGames,
              ...apiGames.where(
                (game) => !cloudGames.any((g) => g.id == game.id),
              ),
            ];
      setState(() {
        _games = append ? [..._games, ...items] : items;
        _gamesTotal = page.total;
        _gamesPage = page.page;
        _gamesUpdatedAt = page.updatedAt;
        _loadingGames = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingGames = false;
        _error = 'No se pudo actualizar el catálogo gaming: $error';
      });
    }
  }

  Future<void> _refreshUpcoming({bool force = false}) async {
    final request = ++_upcomingRequest;
    if (mounted) setState(() => _loadingUpcoming = true);
    try {
      final cached = await widget.gameRepository.fetchReleaseCalendar();
      if (!mounted || request != _upcomingRequest) return;
      if (cached.games.isNotEmpty) {
        final cacheDate = cached.updatedAt;
        setState(() {
          _upcoming = cached.games.map(_toGame).toList();
          _upcomingTotal = cached.games.length;
          _upcomingUpdatedAt = cacheDate;
          _upcomingSource = cached.source;
        });
        final cacheIsFresh =
            cacheDate != null &&
            DateTime.now().difference(cacheDate) < const Duration(hours: 6);
        if (cacheIsFresh && !force) {
          setState(() => _loadingUpcoming = false);
          return;
        }
      }

      final page = await widget.gamingService.getUpcoming(all: true);
      if (!mounted || request != _upcomingRequest) return;
      setState(() {
        _upcoming = page.games.map(_toGame).toList();
        _upcomingTotal = page.total;
        _upcomingUpdatedAt = page.updatedAt;
        _upcomingSource = page.source;
        _loadingUpcoming = false;
      });
      try {
        await widget.gameRepository.saveReleaseCalendar(
          page.games,
          updatedAt: page.updatedAt,
          source: page.source,
        );
      } catch (_) {
        // El calendario sigue disponible desde la API aunque el usuario
        // todavía no haya iniciado sesión o Firestore no esté configurado.
      }
    } catch (_) {
      if (mounted && request == _upcomingRequest)
        setState(() => _loadingUpcoming = false);
    }
  }

  void _selectReleaseDay(DateTime? day) {
    setState(() => _releaseDay = day);
  }

  Future<void> _refreshNews() async {
    if (mounted) setState(() => _loadingNews = true);
    try {
      final page = await widget.gamingService.getNews();
      if (!mounted) return;
      setState(() {
        _news = page;
        _newsUpdatedAt = DateTime.now();
        _loadingNews = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingNews = false);
    }
  }

  void _searchChanged(String value) {
    setState(() => _query = value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      _refreshGames();
    });
  }

  String _newsTopic(GamingNews item) {
    final text = '${item.title} ${item.summary}'.toLowerCase();
    if (RegExp(r'parche|actualiz|update|dlc|expansi[oó]n|temporada')
        .hasMatch(text)) {
      return 'Actualizaciones';
    }
    if (RegExp(r'fecha de lanzamiento|estrena|lanzamiento|sale el|release')
        .hasMatch(text)) {
      return 'Lanzamientos';
    }
    if (RegExp(
      r'torneo|esports|e-sports|campeonato|evento|gamescom|game awards',
    ).hasMatch(text)) {
      return 'Eventos';
    }
    return 'Industria';
  }

  List<GamingNews> get _filteredNews => _news.where((item) {
    final matchesQuery =
        _newsQuery.isEmpty ||
        '${item.title} ${item.summary} ${item.source}'.toLowerCase().contains(
          _newsQuery.toLowerCase(),
        );
    final matchesTopic =
        _newsCategory == 'Todas' || _newsTopic(item) == _newsCategory;
    return matchesQuery && matchesTopic;
  }).toList();

  int get _cartCount => _cart.values.fold(0, (sum, count) => sum + count);
  List<Game> get _cartGames =>
      _cart.keys.map(_findGame).whereType<Game>().toList();
  double get _total => _cart.entries.fold(
    0,
    (sum, entry) => sum + (_findGame(entry.key)?.price ?? 0) * entry.value,
  );

  Game? _findGame(String id) {
    for (final game in _games) {
      if (game.id == id) return game;
    }
    return null;
  }

  void _addToCart(Game game) {
    setState(
      () => _cart.update(game.id, (count) => count + 1, ifAbsent: () => 1),
    );
    _persistCart();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${game.title} agregado al carrito'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _changeQuantity(Game game, int delta) {
    setState(() {
      final next = (_cart[game.id] ?? 0) + delta;
      if (next <= 0) {
        _cart.remove(game.id);
      } else {
        _cart[game.id] = next;
      }
    });
    _persistCart();
  }

  Future<void> _persistCart() => _localStore.saveCart(_cart);

  void _openGamingAssistant() => setState(() => _tab = 3);

  Future<void> _openLogin() async {
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _LoginDialog(authService: widget.authService),
    );
    if (result != null && mounted) {
      setState(() {
        _email = result;
        _profileName =
            widget.authService.currentDisplayName ?? result.split('@').first;
      });
      await _loadAvatar();
      await _loadLibrary();
      await _refreshUpcoming(force: true);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Sesión iniciada como $result')));
    }
  }

  Future<void> _signOut() async {
    await widget.authService.signOut();
    if (mounted)
      setState(() {
        _email = null;
        _profileName = null;
        _avatarUrl = null;
        _avatarError = null;
      });
    await _loadLibrary();
  }

  Future<void> _editProfileName() async {
    final controller = TextEditingController(text: _profileName ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nombre de jugador'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 32,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Cómo te llamamos'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || _email == null) return;
    setState(() => _savingProfile = true);
    try {
      await widget.authService.updateDisplayName(name.trim());
      if (mounted) setState(() => _profileName = name.trim());
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Perfil actualizado.')));
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo actualizar el perfil: $error')),
        );
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _loadAvatar() async {
    final userId = widget.authService.currentUserId;
    if (userId == null) return;
    final localUrl = await _localStore.readAvatarUrl(userId);
    if (mounted && localUrl != null) setState(() => _avatarUrl = localUrl);
    try {
      final cloudUrl = await widget.gameRepository.loadAvatarUrl(userId);
      if (cloudUrl != null && mounted) {
        setState(() => _avatarUrl = cloudUrl);
        await _localStore.saveAvatarUrl(userId, cloudUrl);
      }
    } catch (_) {
      // Keep the cached URL available when the cloud profile cannot be read.
    }
  }

  Future<void> _uploadAvatar() async {
    if (!_cloudinary.isConfigured) {
      setState(
        () => _avatarError =
            'Configura el cloud name y el preset unsigned de Cloudinary.',
      );
      return;
    }
    final userId = widget.authService.currentUserId;
    if (userId == null) {
      setState(() => _avatarError = 'Inicia sesión para guardar tu imagen.');
      return;
    }
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file == null) return;
      setState(() {
        _uploadingAvatar = true;
        _avatarError = null;
      });
      final bytes = await file.readAsBytes();
      final url = await _cloudinary.uploadProfileImage(
        bytes: bytes,
        filename: file.name,
        mimeType: file.mimeType ?? 'image/jpeg',
      );
      await widget.gameRepository.saveAvatarUrl(userId: userId, url: url);
      await _localStore.saveAvatarUrl(userId, url);
      if (mounted)
        setState(() {
          _avatarUrl = url;
          _uploadingAvatar = false;
        });
    } catch (error) {
      if (mounted)
        setState(() {
          _uploadingAvatar = false;
          _avatarError = 'No se pudo subir la imagen: $error';
        });
    }
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) return;
    if (_email == null) {
      await _openLogin();
      if (_email == null || !mounted) return;
    }
    setState(() => _loading = true);
    try {
      await widget.gameRepository.saveOrder(
        email: _email!,
        userId: widget.authService.currentUserId ?? _email!,
        games: _cartGames,
        total: _total,
      );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _loading = false;
        _tab = 0;
      });
      await _persistCart();
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: _mint, size: 42),
          title: const Text('Pedido confirmado'),
          content: const Text(
            'Tu pedido de prueba quedó registrado. No se realizó ningún pago.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Listo'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'No se pudo guardar el pedido: $error';
        });
    }
  }

  Future<void> _openGameDetails(Game game) async {
    final slug = game.slug;
    if (slug == null || slug.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: _panel,
        insetPadding: const EdgeInsets.all(18),
        child: FutureBuilder<VideoGameDetails>(
          future: widget.gamingService.getDetails(slug),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 240,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final details =
                snapshot.data ??
                VideoGameDetails(
                  title: game.title,
                  description: game.description,
                  image: game.imageUrl ?? '',
                  release:
                      game.releaseDate ?? game.priceLabel ?? 'Por anunciar',
                  genres: game.genre.split(' · '),
                  platforms: game.platform.split(' · '),
                  rating: game.rating,
                  url:
                      'https://en.wikipedia.org/wiki/${Uri.encodeComponent(game.title.replaceAll(' ', '_'))}',
                );
            return ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 650, maxHeight: 720),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (details.image.isNotEmpty)
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(22),
                        ),
                        child: Image.network(
                          details.image,
                          width: double.infinity,
                          height: 250,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const SizedBox(height: 90),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            details.title,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (snapshot.hasError) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Información básica del catálogo; no se pudo actualizar la ficha externa.',
                              style: TextStyle(color: _muted, fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children:
                                [
                                      ...details.genres,
                                      ...details.platforms.take(5),
                                    ]
                                    .map(
                                      (v) => Chip(
                                        label: Text(v),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    )
                                    .toList(),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            details.description,
                            style: const TextStyle(
                              color: Color(0xFFD3D5DF),
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _SummaryLine(
                            label: 'Lanzamiento',
                            value: details.release,
                          ),
                          if (details.developer.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _SummaryLine(
                              label: 'Desarrolladora',
                              value: details.developer,
                            ),
                          ],
                          if (details.publisher.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _SummaryLine(
                              label: 'Publicadora',
                              value: details.publisher,
                            ),
                          ],
                          if (game.releaseDateIso != null) ...[
                            const SizedBox(height: 6),
                            const _SourceNote(
                              text: 'Fecha con día publicado por la fuente del calendario.',
                            ),
                          ] else if (details.release.toLowerCase().contains(
                            'por anunciar',
                          )) ...[
                            const SizedBox(height: 6),
                            const _SourceNote(
                              text:
                                  'La fecha exacta todavía no está confirmada.',
                            ),
                          ],
                          if (details.rating > 0) ...[
                            const SizedBox(height: 8),
                            _SummaryLine(
                              label: 'Valoración',
                              value: details.rating.toStringAsFixed(1),
                            ),
                          ],
                          if (details.screenshots.isNotEmpty) ...[
                            const SizedBox(height: 22),
                            const Text(
                              'Imágenes del juego',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 126,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: details.screenshots.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 10),
                                itemBuilder: (context, index) => ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.network(
                                    details.screenshots[index],
                                    width: 190,
                                    height: 126,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 190,
                                      color: _ink,
                                      child: const Icon(
                                        Icons.broken_image_outlined,
                                        color: _muted,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () => launchUrl(
                                Uri.parse(
                                  details.trailerUrl.isNotEmpty
                                      ? details.trailerUrl
                                      : 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${game.title} tráiler oficial videojuego')}',
                                ),
                                mode: LaunchMode.externalApplication,
                              ),
                              icon: const Icon(
                                Icons.play_circle_outline_rounded,
                              ),
                              label: Text(
                                details.trailerUrl.isNotEmpty
                                    ? 'Ver tráiler'
                                    : 'Buscar tráiler del juego',
                              ),
                            ),
                          ),
                          if (details.similarGames.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const Text(
                              'Juegos similares',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 7,
                              runSpacing: 4,
                              children: details.similarGames
                                  .map(
                                    (title) => Chip(
                                      avatar: const Icon(
                                        Icons.videogame_asset_outlined,
                                        size: 15,
                                      ),
                                      label: Text(title),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                          const SizedBox(height: 8),
                          _SourceNote(
                            text:
                                'Ficha consultada en ${Uri.tryParse(details.url)?.host ?? 'fuente externa'}. Las imágenes adicionales y datos del estudio dependen de la información pública disponible.',
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              onPressed: () => _toggleLibrary(game),
                              icon: Icon(
                                _library.containsKey(game.id)
                                    ? Icons.bookmark_remove_outlined
                                    : Icons.bookmark_add_outlined,
                              ),
                              label: Text(
                                _library.containsKey(game.id)
                                    ? 'Quitar de mi biblioteca'
                                    : 'Guardar en mi biblioteca',
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(Icons.close),
                                  label: const Text('Cerrar'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => launchUrl(
                                    Uri.parse(details.url),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  icon: const Icon(Icons.open_in_new),
                                  label: const Text('Más información'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: IndexedStack(
        index: _tab,
        children: [
          _buildHome(),
          _buildUpcoming(),
          _buildNews(),
          _GamingAssistantScreen(
            service: widget.gamingService,
            news: _news,
            games: [
              ..._games.where((game) => game.slug != null).take(12),
              ..._upcoming.take(12),
            ],
          ),
          _buildAccount(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        backgroundColor: const Color(0xFF11131C),
        indicatorColor: _violet.withValues(alpha: .18),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: 'Descubrir',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _releaseRemindersCount > 0,
              label: Text('$_releaseRemindersCount'),
              child: Icon(Icons.calendar_month_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: _releaseRemindersCount > 0,
              label: Text('$_releaseRemindersCount'),
              child: Icon(Icons.calendar_month),
            ),
            label: 'Estrenos',
          ),
          const NavigationDestination(
            icon: Icon(Icons.newspaper_outlined),
            selectedIcon: Icon(Icons.newspaper),
            label: 'Noticias',
          ),
          const NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'IA Gamer',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Cuenta',
          ),
        ],
      ),
    );
  }

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _ink,
    surfaceTintColor: Colors.transparent,
    titleSpacing: 20,
    title: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _violet,
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(
            Icons.sports_esports_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'GameVault',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -.4),
        ),
      ],
    ),
    actions: [
      IconButton(
        tooltip: 'Consultar a GameVault IA',
        onPressed: _openGamingAssistant,
        icon: const Icon(Icons.auto_awesome_rounded, color: _violet),
      ),
      IconButton(
        tooltip: 'Buscar',
        onPressed: () {
          setState(() => _tab = 0);
          FocusScope.of(context).requestFocus(FocusNode());
        },
        icon: const Icon(Icons.search_rounded),
      ),
      if (MediaQuery.sizeOf(context).width < 520)
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: IconButton(
            tooltip: _email == null ? 'Iniciar sesión' : 'Mi cuenta',
            onPressed: _email == null
                ? _openLogin
                : () => setState(() => _tab = 4),
            icon: Icon(
              _email == null
                  ? Icons.person_outline
                  : Icons.verified_user_outlined,
            ),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.only(right: 14),
          child: TextButton.icon(
            onPressed: _email == null
                ? _openLogin
                : () => setState(() => _tab = 4),
            icon: Icon(
              _email == null
                  ? Icons.person_outline
                  : Icons.verified_user_outlined,
              size: 18,
            ),
            label: Text(_email == null ? 'Iniciar sesión' : 'Mi cuenta'),
          ),
        ),
    ],
  );

  Widget _buildHome() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth > 1200
            ? 1160.0
            : constraints.maxWidth;
        final columns = constraints.maxWidth >= 1050
            ? 4
            : constraints.maxWidth >= 690
            ? 3
            : constraints.maxWidth >= 390
            ? 2
            : 1;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Center(
            child: SizedBox(
              width: maxWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HeroBanner(onExplore: () => setState(() => _tab = 1)),
                  const SizedBox(height: 28),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Explora videojuegos',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -.5,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Descubre juegos de PC, consolas y más plataformas.',
                              style: TextStyle(color: _muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualizar catálogo',
                        onPressed: _loadingGames ? null : () => _refreshGames(),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _searchController,
                    onChanged: _searchChanged,
                    onSubmitted: (_) => _refreshGames(),
                    decoration: InputDecoration(
                      hintText: 'Busca un juego, género o plataforma',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                _searchChanged('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      const Chip(
                        avatar: Icon(Icons.sports_esports, size: 16),
                        label: Text('PC · consolas · móvil'),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.calendar_month, size: 16),
                        label: const Text('Mira próximos estrenos'),
                        onPressed: () => setState(() => _tab = 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _FreshnessLabel(
                    updatedAt: _gamesUpdatedAt,
                    loading: _loadingGames,
                    source:
                        'Catálogo gaming · ${_gamesTotal > 0 ? _gamesTotal.toString() : '50'} juegos',
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse('https://www.wikipedia.org'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.open_in_new, size: 14),
                      label: const Text('Información ampliada de los juegos'),
                    ),
                  ),
                  if (_error != null)
                    _ProxyNotice(
                      message: _error!,
                      onRetry: () => _refreshGames(),
                    ),
                  if (_loadingGames && _games.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(60),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (!_loadingGames && _games.isEmpty)
                    const _EmptyGamingState(
                      message: 'No encontramos juegos con esa búsqueda.',
                    ),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _games.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: columns == 1 ? 1.35 : .92,
                    ),
                    itemBuilder: (context, index) => _GameCard(
                      game: _games[index],
                      onTap: () => _openGameDetails(_games[index]),
                      isSaved: _library.containsKey(_games[index].id),
                      onSave: () => _toggleLibrary(_games[index]),
                    ),
                  ),
                  if (_games.isNotEmpty && _games.length < _gamesTotal) ...[
                    const SizedBox(height: 18),
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: _loadingGames
                            ? null
                            : () => _refreshGames(append: true),
                        icon: _loadingGames
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.expand_more),
                        label: const Text('Cargar más videojuegos'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  const _TrustStrip(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildUpcoming() {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1050
        ? 4
        : width >= 690
        ? 3
        : width >= 390
        ? 2
        : 1;
    final now = DateTime.now();
    final selectedMonth = DateTime(
      now.year,
      now.month + (_releaseMonthOffset ?? 0),
      1,
    );
    final dayCount = _releaseMonthOffset == null
        ? 14
        : DateUtils.getDaysInMonth(selectedMonth.year, selectedMonth.month);
    final days = List.generate(
      dayCount,
      (i) => _releaseMonthOffset == null
          ? DateTime(now.year, now.month, now.day + i)
          : DateTime(selectedMonth.year, selectedMonth.month, i + 1),
    );
    final platforms =
        _upcoming
            .expand(
              (game) => game.platform.split('·').map((value) => value.trim()),
            )
            .where(
              (value) =>
                  value.isNotEmpty && value != 'Plataformas no verificadas',
            )
            .toSet()
            .toList()
          ..sort();
    final visible = _upcoming.where((game) {
      final releaseDate = DateTime.tryParse(game.releaseDateIso ?? '');
      final matchesDay =
          _releaseDay == null || DateUtils.isSameDay(releaseDate, _releaseDay);
      final matchesMonth =
          _releaseMonthOffset == null ||
          (releaseDate != null &&
              releaseDate.year == selectedMonth.year &&
              releaseDate.month == selectedMonth.month);
      final matchesPlatform =
          _releasePlatform == 'Todas' ||
          game.platform.toLowerCase().contains(_releasePlatform.toLowerCase());
      final matchesFollowed =
          !_onlyFollowedUpcoming || _library.containsKey(game.id);
      final matchesSearch =
          _query.isEmpty ||
          '${game.title} ${game.genre} ${game.platform}'.toLowerCase().contains(
            _query.toLowerCase(),
          );
      return matchesDay &&
          matchesMonth &&
          matchesPlatform &&
          matchesFollowed &&
          matchesSearch;
    }).toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1160),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Calendario de estrenos',
                          style: TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -.6,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Próximos lanzamientos de videojuegos para distintas plataformas.',
                          style: TextStyle(color: _muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Actualizar estrenos',
                    onPressed: _loadingUpcoming
                        ? null
                        : () => _refreshUpcoming(force: true),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (_watchSoonGames.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _mint.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _mint.withValues(alpha: .28)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.notifications_active_outlined,
                        color: _mint,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${_watchSoonGames.length} juego${_watchSoonGames.length == 1 ? '' : 's'} de tu biblioteca sale${_watchSoonGames.length == 1 ? '' : 'n'} en los próximos 7 días.',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _onlyFollowedUpcoming = !_onlyFollowedUpcoming;
                          _releaseDay = null;
                          _releaseMonthOffset = null;
                        }),
                        child: Text(
                          _onlyFollowedUpcoming ? 'Ver todos' : 'Verlos',
                        ),
                      ),
                    ],
                  ),
                ),
              Text('Mes', style: TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 7),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: const Text('Todos los meses'),
                        selected: _releaseMonthOffset == null,
                        onSelected: (_) => setState(() {
                          _releaseMonthOffset = null;
                          _releaseDay = null;
                        }),
                      ),
                    ),
                    ...List.generate(12, (offset) {
                      final month = DateTime(now.year, now.month + offset, 1);
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(_monthName(month.month, short: false)),
                          selected: _releaseMonthOffset == offset,
                          onSelected: (_) => setState(() {
                            _releaseMonthOffset = offset;
                            _releaseDay = null;
                          }),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('Día', style: TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 7),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 9),
                      child: ChoiceChip(
                        label: const Text('Todos'),
                        selected: _releaseDay == null,
                        onSelected: (_) => _selectReleaseDay(null),
                      ),
                    ),
                    ...days.map(
                      (day) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            '${_weekday(day.weekday)}  ${day.day}/${day.month}',
                          ),
                          selected: DateUtils.isSameDay(day, _releaseDay),
                          onSelected: (_) => _selectReleaseDay(day),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('Plataforma', style: TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 4,
                children: ['Todas', ...platforms]
                    .map(
                      (platform) => FilterChip(
                        label: Text(platform),
                        selected: _releasePlatform == platform,
                        onSelected: (_) =>
                            setState(() => _releasePlatform = platform),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              _FreshnessLabel(
                updatedAt: _upcomingUpdatedAt,
                loading: _loadingUpcoming,
                source:
                    'Estrenos gaming · ${_upcomingTotal > 0 ? _upcomingTotal.toString() : 'fechas confirmadas'}',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(
                      'https://www.opera.com/gx/features/release-calendar',
                    ),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: Text(
                    _upcomingSource.isEmpty
                        ? 'Fuentes de estrenos gaming'
                        : 'Fuentes: $_upcomingSource',
                  ),
                ),
              ),
              if (_loadingUpcoming && _upcoming.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(60),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (!_loadingUpcoming && _upcoming.isEmpty)
                const _EmptyGamingState(
                  message: 'No hay fechas completas confirmadas en las noticias disponibles. Vuelve a revisar pronto.',
                ),
              if (visible.isEmpty && _upcoming.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'No hay estrenos registrados para ese día.',
                      style: TextStyle(color: _muted),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visible.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: columns == 1 ? 1.35 : .92,
                ),
                itemBuilder: (context, index) => _GameCard(
                  game: visible[index],
                  onTap: () => _openGameDetails(visible[index]),
                  isSaved: _library.containsKey(visible[index].id),
                  onSave: () => _toggleLibrary(visible[index]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNews() {
    return RefreshIndicator(
      onRefresh: _refreshNews,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Novedades gaming',
                              style: TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -.6,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              'Noticias de videojuegos, estudios, consolas y cultura gaming.',
                              style: TextStyle(color: _muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualizar noticias',
                        onPressed: _loadingNews ? null : _refreshNews,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _FreshnessLabel(
                    updatedAt: _newsUpdatedAt,
                    loading: _loadingNews,
                    source: 'Noticias gaming · resúmenes automáticos',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (value) => setState(() => _newsQuery = value),
                    decoration: const InputDecoration(
                      hintText: 'Buscar juego, tema o medio',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    children:
                        const [
                              'Todas',
                              'Lanzamientos',
                              'Actualizaciones',
                              'Industria',
                              'Eventos',
                            ]
                            .map(
                              (topic) => ChoiceChip(
                                label: Text(topic),
                                selected: _newsCategory == topic,
                                onSelected: (_) =>
                                    setState(() => _newsCategory = topic),
                              ),
                            )
                            .toList(),
                  ),
                  if (_news.isNotEmpty && _filteredNews.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 26),
                      child: Center(
                        child: Text(
                          'No hay noticias para ese filtro.',
                          style: TextStyle(color: _muted),
                        ),
                      ),
                    ),
                  if (_loadingNews && _news.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(60),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (!_loadingNews && _news.isEmpty)
                    const _EmptyGamingState(
                      message: 'No se pudo cargar el feed. Vuelve a intentarlo en unos minutos.',
                    ),
                  ..._filteredNews.map(
                    (item) => _NewsCard(
                      item: item,
                      category: _newsTopic(item),
                      onOpen: () => _openNewsArticle(item),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openNewsArticle(GamingNews item) async {
    Future<GamingNewsArticle> request = widget.gamingService.getNewsArticle(
      item,
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          backgroundColor: _panel,
          insetPadding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850, maxHeight: 820),
            child: FutureBuilder<GamingNewsArticle>(
              future: request,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SizedBox(
                    height: 360,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 14),
                          Text(
                            'Abriendo el resumen de la noticia…',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }
                if (snapshot.hasError || !snapshot.hasData) {
                  return Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.article_outlined,
                          size: 44,
                          color: _violet,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No se pudo preparar el resumen',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${snapshot.error ?? 'Intenta de nuevo.'}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _muted),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          children: [
                            OutlinedButton(
                              onPressed: () => setDialogState(
                                () => request = widget.gamingService
                                    .getNewsArticle(item),
                              ),
                              child: const Text('Reintentar'),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: () => launchUrl(
                                Uri.parse(item.url),
                                mode: LaunchMode.externalApplication,
                              ),
                              icon: const Icon(Icons.open_in_new),
                              label: const Text('Abrir noticia original'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }
                final article = snapshot.data!;
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (article.image.isNotEmpty)
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                          child: Image.network(
                            _newsImageProxy(article.image),
                            width: double.infinity,
                            height: 280,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                _articleImagePlaceholder(),
                          ),
                        )
                      else
                        _articleImagePlaceholder(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _newsBadge(article.source, _violet),
                                _newsBadge(
                                  article.isFallback
                                      ? 'RESUMEN DEL FEED'
                                      : 'RESUMEN',
                                  _mint,
                                ),
                                Text(
                                  '${article.date.day.toString().padLeft(2, '0')}/${article.date.month.toString().padLeft(2, '0')}/${article.date.year}',
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              article.title,
                              style: const TextStyle(
                                fontSize: 25,
                                height: 1.2,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (article.author.isNotEmpty) ...[
                              const SizedBox(height: 7),
                              Text(
                                'Por ${article.author}',
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            if (article.isFallback) ...[
                              const _SourceNote(
                                text: 'La API no respondió; se muestra el resumen gaming del feed y se mantiene el enlace a la fuente original.',
                              ),
                              const SizedBox(height: 12),
                            ],
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: _ink,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: _violet.withValues(alpha: .23),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.auto_awesome,
                                        color: _violet,
                                        size: 18,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Resumen',
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    article.summary,
                                    style: const TextStyle(
                                      color: Color(0xFFD3D5DF),
                                      height: 1.6,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (article.keyPoints.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              const Text(
                                'Puntos clave',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ...article.keyPoints.map(
                                (point) => Padding(
                                  padding: const EdgeInsets.only(bottom: 9),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.check_circle_outline,
                                        color: _mint,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          point,
                                          style: const TextStyle(
                                            color: Color(0xFFD3D5DF),
                                            height: 1.45,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (article.articleText.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Text(
                                'Lo que cuenta la fuente',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                article.articleText,
                                maxLines: 9,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _muted,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        Navigator.pop(dialogContext),
                                    icon: const Icon(Icons.close),
                                    label: const Text('Cerrar'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () => launchUrl(
                                      Uri.parse(article.url),
                                      mode: LaunchMode.externalApplication,
                                    ),
                                    icon: const Icon(Icons.open_in_new),
                                    label: const Text('Leer artículo completo'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Center(
                              child: Text(
                                'Resumen generado con el texto disponible del medio. Abre el original para leerlo completo.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _muted, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _articleImagePlaceholder() => Container(
    width: double.infinity,
    height: 220,
    color: const Color(0xFF242039),
    alignment: Alignment.center,
    child: const Icon(Icons.newspaper_rounded, size: 58, color: _violet),
  );

  Widget _newsBadge(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900),
    ),
  );

  String _weekday(int weekday) =>
      const ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'][weekday - 1];

  String _monthName(int month, {bool short = true}) {
    const names = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    final value = names[month - 1];
    return short
        ? '${value.substring(0, 1).toUpperCase()}${value.substring(1, 3)}'
        : '${value[0].toUpperCase()}${value.substring(1)}';
  }

  Widget _buildCart() {
    if (_cart.isEmpty) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  size: 40,
                  color: _violet,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Tu carrito está vacío',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 7),
              const Text(
                'Explora el catálogo y agrega los juegos que te interesan.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => setState(() => _tab = 0),
                icon: const Icon(Icons.explore_outlined),
                label: const Text('Ver catálogo'),
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Tu carrito',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              '$_cartCount artículo${_cartCount == 1 ? '' : 's'} listo${_cartCount == 1 ? '' : 's'} para tu pedido.',
              style: const TextStyle(color: _muted),
            ),
            const SizedBox(height: 20),
            ..._cartGames.map(
              (game) => _CartRow(
                game: game,
                quantity: _cart[game.id]!,
                onMinus: () => _changeQuantity(game, -1),
                onPlus: () => _changeQuantity(game, 1),
                onRemove: () => setState(() => _cart.remove(game.id)),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _panel,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  _SummaryLine(label: 'Subtotal', value: _money(_total)),
                  const SizedBox(height: 10),
                  const _SummaryLine(label: 'Envío digital', value: 'Gratis'),
                  const Divider(height: 24),
                  _SummaryLine(
                    label: 'Total',
                    value: _money(_total),
                    large: true,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _loading ? null : _checkout,
                      child: Padding(
                        padding: const EdgeInsets.all(13),
                        child: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Confirmar pedido'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Pedido de demostración · no se realizará ningún cobro',
                    style: TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileStat(String label, String value, IconData icon) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, size: 19, color: _violet),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, fontSize: 10),
          ),
        ],
      ),
    ),
  );

  Widget _buildAccount() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            if (_email == null) ...[
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: const Icon(
                  Icons.person_outline_rounded,
                  size: 40,
                  color: _violet,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Tu cuenta GameVault',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Guarda juegos en tu biblioteca y recibe avisos de sus estrenos.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted),
              ),
              const SizedBox(height: 18),
              Center(
                child: FilledButton.icon(
                  onPressed: _openLogin,
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('Iniciar sesión'),
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(
                    colors: [
                      _violet.withValues(alpha: .28),
                      _panel,
                      const Color(0xFF153335),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(color: _violet.withValues(alpha: .18)),
                ),
                child: Row(
                  children: [
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        CircleAvatar(
                          radius: 42,
                          backgroundColor: _violet.withValues(alpha: .2),
                          backgroundImage: _avatarUrl == null
                              ? null
                              : NetworkImage(_avatarUrl!),
                          child: _avatarUrl == null
                              ? const Icon(
                                  Icons.person_rounded,
                                  size: 40,
                                  color: _violet,
                                )
                              : null,
                        ),
                        IconButton.filled(
                          tooltip: 'Cambiar foto de perfil',
                          onPressed: _uploadingAvatar ? null : _uploadAvatar,
                          icon: _uploadingAvatar
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.photo_camera_outlined,
                                  size: 17,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 17),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PERFIL DE JUGADOR',
                            style: TextStyle(
                              color: _mint,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _profileName?.isNotEmpty == true
                                ? _profileName!
                                : 'Jugador GameVault',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _email!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar nombre de jugador',
                      onPressed: _savingProfile ? null : _editProfileName,
                      icon: _savingProfile
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
              ),
              Center(
                child: TextButton.icon(
                  onPressed: _uploadingAvatar ? null : _uploadAvatar,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Subir foto con Cloudinary'),
                ),
              ),
              if (_avatarError != null)
                Text(
                  _avatarError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              const SizedBox(height: 8),
              const SizedBox(height: 16),
              Row(
                children: [
                  _profileStat(
                    'Guardados',
                    '${_library.length}',
                    Icons.bookmarks_outlined,
                  ),
                  const SizedBox(width: 10),
                  _profileStat(
                    'Jugando',
                    '${_library.values.where((item) => item.status == 'Jugando').length}',
                    Icons.sports_esports_outlined,
                  ),
                  const SizedBox(width: 10),
                  _profileStat(
                    'Completados',
                    '${_library.values.where((item) => item.status == 'Completado').length}',
                    Icons.task_alt_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Mi biblioteca',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              const Text(
                'Organiza lo que quieres jugar, lo que estás jugando y tus partidas terminadas.',
                style: TextStyle(color: _muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_done_outlined, color: _mint),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.authService is DemoAuthService
                            ? 'Biblioteca local de demostración.'
                            : 'Biblioteca sincronizada con tu cuenta GameVault.',
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            _buildLibrarySection(),
            if (_email != null) ...[
              const SizedBox(height: 18),
              Center(
                child: OutlinedButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Cerrar sesión'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLibrarySection() {
    final items =
        _library.values
            .where(
              (item) =>
                  _libraryStatusFilter == 'Todos' ||
                  item.status == _libraryStatusFilter,
            )
            .toList()
          ..sort((a, b) => a.game.title.compareTo(b.game.title));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Juegos guardados',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            if (_libraryLoading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Text('${_library.length}', style: const TextStyle(color: _muted)),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['Todos', ...libraryStatuses]
                .map(
                  (status) => Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: ChoiceChip(
                      label: Text(status),
                      selected: _libraryStatusFilter == status,
                      onSelected: (_) =>
                          setState(() => _libraryStatusFilter = status),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                _library.isEmpty
                    ? 'Toca el marcador de un juego para guardarlo aquí.'
                    : 'No hay juegos con este estado.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
            ),
          ),
        ...items.map(
          (item) => Card(
            color: _panel,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 3,
              ),
              leading: SizedBox(
                width: 48,
                height: 52,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: _GameArtwork(game: item.game),
                ),
              ),
              title: Text(
                item.game.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                item.game.releaseDate ?? item.game.genre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
              onTap: () => _openGameDetails(item.game),
              trailing: PopupMenuButton<String>(
                tooltip: 'Cambiar estado o quitar juego',
                onSelected: (value) {
                  if (value == 'remove') {
                    _removeLibraryItem(item.game.id);
                  } else {
                    _setLibraryStatus(item.game, value);
                  }
                },
                itemBuilder: (_) => [
                  ...libraryStatuses.map(
                    (status) => PopupMenuItem(
                      value: status,
                      child: Row(
                        children: [
                          if (status == item.status)
                            const Icon(Icons.check, size: 17),
                          if (status == item.status) const SizedBox(width: 7),
                          Text(status),
                        ],
                      ),
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Quitar de la biblioteca'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.status,
                        style: const TextStyle(color: _violet, fontSize: 11),
                      ),
                      const Icon(Icons.expand_more, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showGame(Game game) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      builder: (sheetContext) => _GameDetails(
        game: game,
        onAdd: () {
          Navigator.pop(sheetContext);
          _addToCart(game);
        },
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.onExplore});
  final VoidCallback onExplore;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(26),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      gradient: const LinearGradient(
        colors: [Color(0xFF29205A), Color(0xFF171A31), Color(0xFF113D45)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .07)),
    ),
    child: Stack(
      children: [
        Positioned(
          right: 18,
          top: -14,
          bottom: -10,
          child: Icon(
            Icons.sports_esports_rounded,
            size: 168,
            color: Colors.white.withValues(alpha: .06),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _mint.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'TU SIGUIENTE NIVEL EMPIEZA AQUÍ',
                  style: TextStyle(
                    color: _mint,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .7,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Juega a tu manera.',
                style: TextStyle(
                  fontSize: 31,
                  height: 1.04,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 9),
              const Text(
                'Descubre historias que se quedan contigo.',
                style: TextStyle(color: Color(0xFFD0CDE0), fontSize: 14),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onExplore,
                icon: const Icon(Icons.arrow_downward_rounded, size: 17),
                label: const Text('Explorar juegos'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.game,
    required this.onTap,
    required this.isSaved,
    required this.onSave,
  });
  final Game game;
  final VoidCallback onTap;
  final bool isSaved;
  final VoidCallback onSave;
  @override
  Widget build(BuildContext context) => Material(
    color: _panel,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _GameArtwork(game: game),
                if (game.badge != null)
                  Positioned(
                    left: 11,
                    top: 11,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _mint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        game.badge!,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                if (game.rating > 0)
                  Positioned(
                    right: 11,
                    top: 11,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .35),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            color: Color(0xFFFFD166),
                            size: 13,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            game.rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: IconButton.filledTonal(
                    tooltip: isSaved
                        ? 'Quitar de mi biblioteca'
                        : 'Guardar en mi biblioteca',
                    onPressed: onSave,
                    icon: Icon(
                      isSaved
                          ? Icons.bookmark_added_rounded
                          : Icons.bookmark_add_outlined,
                      color: isSaved ? _mint : Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${game.genre}  ·  ${game.platform}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _muted, fontSize: 10),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        game.priceLabel ?? _money(game.price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: _mint,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 34,
                      width: 38,
                      child: IconButton.filledTonal(
                        tooltip: 'Ver información del juego',
                        padding: EdgeInsets.zero,
                        onPressed: onTap,
                        icon: const Icon(Icons.info_outline_rounded, size: 19),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _GameArtwork extends StatelessWidget {
  const _GameArtwork({required this.game});
  final Game game;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(game.color),
              Color(game.color).withValues(alpha: .42),
              const Color(0xFF11131C),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
      ),
      if (game.imageUrl != null && game.imageUrl!.isNotEmpty)
        Image.network(
          game.imageUrl!,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
    ],
  );
}

class _FreshnessLabel extends StatelessWidget {
  const _FreshnessLabel({
    required this.updatedAt,
    required this.loading,
    required this.source,
  });
  final DateTime? updatedAt;
  final bool loading;
  final String source;
  @override
  Widget build(BuildContext context) {
    final stamp = updatedAt == null
        ? 'Consultando'
        : '${updatedAt!.day.toString().padLeft(2, '0')}/${updatedAt!.month.toString().padLeft(2, '0')} ${updatedAt!.hour.toString().padLeft(2, '0')}:${updatedAt!.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
            loading ? Icons.sync_rounded : Icons.cloud_done_outlined,
            size: 15,
            color: loading ? _violet : _mint,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '$source · actualizado $stamp',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ),
          if (loading)
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
        ],
      ),
    );
  }
}

class _ProxyNotice extends StatelessWidget {
  const _ProxyNotice({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF3B2B16),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.info_outline, color: Color(0xFFFFC46B)),
        const SizedBox(width: 9),
        Expanded(child: Text(message, style: const TextStyle(fontSize: 12))),
        TextButton(onPressed: onRetry, child: const Text('Reintentar')),
      ],
    ),
  );
}

class _EmptyGamingState extends StatelessWidget {
  const _EmptyGamingState({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 50),
    child: Center(
      child: Column(
        children: [
          const Icon(
            Icons.videogame_asset_off_outlined,
            size: 38,
            color: _muted,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
        ],
      ),
    ),
  );
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({
    required this.item,
    required this.category,
    required this.onOpen,
  });
  final GamingNews item;
  final String category;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => Card(
    color: _panel,
    margin: const EdgeInsets.only(top: 12),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: item.image.isEmpty
                  ? _newsCardImagePlaceholder()
                  : Image.network(
                      _newsImageProxy(item.image),
                      width: double.infinity,
                      height: 165,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _newsCardImagePlaceholder(),
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _violet.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    item.source,
                    style: const TextStyle(
                      color: _violet,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .07),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    category,
                    style: const TextStyle(color: Colors.white70, fontSize: 9),
                  ),
                ),
                const Spacer(),
                Text(
                  '${item.date.day.toString().padLeft(2, '0')}/${item.date.month.toString().padLeft(2, '0')}/${item.date.year}',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              item.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            if (item.summary.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                item.summary,
                style: const TextStyle(color: _muted, height: 1.4),
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.auto_awesome, size: 15),
                label: const Text('Ver resumen'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _newsCardImagePlaceholder() => Container(
  width: double.infinity,
  height: 165,
  color: const Color(0xFF242039),
  alignment: Alignment.center,
  child: const Icon(Icons.newspaper_rounded, size: 42, color: _violet),
);

String _newsImageProxy(String image) =>
    Uri.parse('${GamingDataService.baseUrl}/image')
        .replace(queryParameters: {'url': image})
        .toString();

class _GamingAssistantScreen extends StatefulWidget {
  const _GamingAssistantScreen({
    required this.service,
    required this.games,
    required this.news,
  });
  final GamingDataService service;
  final List<Game> games;
  final List<GamingNews> news;
  @override
  State<_GamingAssistantScreen> createState() => _GamingAssistantScreenState();
}

class _GamingAssistantScreenState extends State<_GamingAssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<GamingChatLine> _messages = [
    const GamingChatLine(
      'assistant',
      '¡Hola! Soy GameVault IA. Pregúntame sobre videojuegos, consolas, historias, recomendaciones o próximos lanzamientos.',
    ),
  ];
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? suggested]) async {
    final question = (suggested ?? _input.text).trim();
    if (question.isEmpty || _busy) return;
    final history = List<GamingChatLine>.of(_messages);
    setState(() {
      _messages.add(GamingChatLine('user', question));
      _busy = true;
      _input.clear();
    });
    try {
      final answer = await widget.service.askAssistant(
        question,
        history,
        widget.games,
        widget.news,
      );
      if (mounted)
        setState(() => _messages.add(GamingChatLine('assistant', answer)));
    } catch (error) {
      if (mounted)
        setState(
          () => _messages.add(
            GamingChatLine(
              'assistant',
              'No pude responder: ${error.toString().replaceFirst('Exception: ', '')}',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients)
            _scroll.animateTo(
              _scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 650;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Padding(
            padding: EdgeInsets.all(compact ? 14 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: _violet.withValues(alpha: .2),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(Icons.auto_awesome, color: _violet),
                    ),
                    const SizedBox(width: 13),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GameVault IA',
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Tu asistente para todo lo relacionado con videojuegos.',
                            style: TextStyle(color: _muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _promptChip('Recomiéndame un RPG para empezar'),
                    _promptChip('¿Qué juegos salen pronto?'),
                    _promptChip('Resúmeme las noticias gaming recientes'),
                    _promptChip('Explícame el lore de Elden Ring'),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages.length + (_busy ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (_busy && index == _messages.length)
                          return const Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        final line = _messages[index];
                        final user = line.role == 'user';
                        return Align(
                          alignment: user
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            constraints: const BoxConstraints(maxWidth: 700),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: user
                                  ? _violet.withValues(alpha: .25)
                                  : const Color(0xFF202433),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: line.role == 'assistant'
                                ? _AssistantAnswerText(text: line.text)
                                : SelectableText(
                                    line.text,
                                    style: const TextStyle(height: 1.45),
                                  ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Pregunta algo sobre videojuegos…',
                          prefixIcon: Icon(Icons.chat_bubble_outline),
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _busy ? null : _send,
                        child: const Icon(Icons.send_rounded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                const Text(
                  'GameVault IA responde sobre gaming y recomienda juegos del catálogo.',
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _promptChip(String text) => ActionChip(
    label: Text(text),
    onPressed: _busy ? null : () => _send(text),
  );
}

class _AssistantAnswerText extends StatefulWidget {
  const _AssistantAnswerText({required this.text});
  final String text;

  @override
  State<_AssistantAnswerText> createState() => _AssistantAnswerTextState();
}

class _AssistantAnswerTextState extends State<_AssistantAnswerText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void didUpdateWidget(covariant _AssistantAnswerText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _disposeRecognizers();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    final pattern = RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+)\)');
    var cursor = 0;
    for (final match in pattern.allMatches(widget.text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: widget.text.substring(cursor, match.start)));
      }
      final url = match.group(2)!;
      final recognizer = TapGestureRecognizer()
        ..onTap = () =>
            launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(
            color: _mint,
            decoration: TextDecoration.underline,
          ),
          recognizer: recognizer,
        ),
      );
      cursor = match.end;
    }
    if (cursor < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(cursor)));
    }
    return SelectableText.rich(
      TextSpan(children: spans),
      style: const TextStyle(height: 1.45),
    );
  }
}

class _GameDetails extends StatelessWidget {
  const _GameDetails({required this.game, required this.onAdd});
  final Game game;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 210,
            width: double.infinity,
            child: _GameArtwork(game: game),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        game.title,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const Icon(Icons.star_rounded, color: Color(0xFFFFD166)),
                    const SizedBox(width: 4),
                    Text(game.rating.toStringAsFixed(1)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${game.genre}  ·  ${game.platform}',
                  style: const TextStyle(color: _muted),
                ),
                const SizedBox(height: 16),
                Text(
                  game.description,
                  style: const TextStyle(
                    color: Color(0xFFD3D5DF),
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        game.priceLabel ?? _money(game.price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _mint,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: onAdd,
                      icon: const Icon(Icons.add_shopping_cart_rounded),
                      label: const Text('Agregar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CartRow extends StatelessWidget {
  const _CartRow({
    required this.game,
    required this.quantity,
    required this.onMinus,
    required this.onPlus,
    required this.onRemove,
  });
  final Game game;
  final int quantity;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 74,
          height: 76,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _GameArtwork(game: game),
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                game.title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${game.genre} · ${game.priceLabel ?? _money(game.price)}',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: onMinus,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.remove, size: 15),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    child: Text('$quantity'),
                  ),
                  IconButton.filledTonal(
                    onPressed: onPlus,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add, size: 15),
                  ),
                ],
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Quitar',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline, color: _muted, size: 20),
            ),
            Text(
              _money(game.price * quantity),
              style: const TextStyle(fontWeight: FontWeight.w800, color: _mint),
            ),
          ],
        ),
      ],
    ),
  );
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.label,
    required this.value,
    this.large = false,
  });
  final String label;
  final String value;
  final bool large;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        label,
        style: TextStyle(
          color: large ? Colors.white : _muted,
          fontSize: large ? 16 : 13,
          fontWeight: large ? FontWeight.w800 : FontWeight.normal,
        ),
      ),
      const Spacer(),
      Text(
        value,
        style: TextStyle(
          color: large ? _mint : Colors.white,
          fontSize: large ? 20 : 13,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

class _SourceNote extends StatelessWidget {
  const _SourceNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(color: _muted, fontSize: 11, height: 1.35),
        ),
      ),
    ],
  );
}

class _TrustStrip extends StatelessWidget {
  const _TrustStrip();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 18),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(18),
    ),
    child: const Wrap(
      spacing: 22,
      runSpacing: 12,
      alignment: WrapAlignment.spaceAround,
      children: [
        _TrustItem(icon: Icons.devices_rounded, text: 'Varias plataformas'),
        _TrustItem(
          icon: Icons.calendar_month_rounded,
          text: 'Próximos estrenos',
        ),
        _TrustItem(icon: Icons.auto_awesome_rounded, text: 'IA de videojuegos'),
      ],
    ),
  );
}

class _TrustItem extends StatelessWidget {
  const _TrustItem({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: _mint, size: 18),
      const SizedBox(width: 7),
      Text(text, style: const TextStyle(color: _muted, fontSize: 12)),
    ],
  );
}

class _NavCartIcon extends StatelessWidget {
  const _NavCartIcon({required this.count, this.selected = false});
  final int count;
  final bool selected;
  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    label: Text('$count'),
    child: Icon(selected ? Icons.shopping_bag : Icons.shopping_bag_outlined),
  );
}

class _LoginDialog extends StatefulWidget {
  const _LoginDialog({required this.authService});
  final AuthService authService;
  @override
  State<_LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<_LoginDialog> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final email = _creating
          ? await widget.authService.createAccount(_email.text, _password.text)
          : await widget.authService.signIn(_email.text, _password.text);
      if (mounted) Navigator.pop(context, email);
    } on FirebaseAuthException catch (e) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = e.message ?? 'No se pudo completar el acceso.';
        });
    } on FormatException catch (e) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = e.message;
        });
    } catch (_) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = 'Ocurrió un error. Revisa los datos e inténtalo de nuevo.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: _panel,
    title: Text(
      _creating ? 'Crea tu cuenta' : 'Bienvenido de nuevo',
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
    content: SizedBox(
      width: 390,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _creating
                  ? 'Regístrate para continuar con tu pedido.'
                  : 'Ingresa para confirmar tu pedido.',
              style: const TextStyle(color: _muted),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Correo electrónico',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: (value) => value == null || !value.contains('@')
                  ? 'Ingresa un correo válido'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: !_showPassword,
              decoration: InputDecoration(
                labelText: 'Contraseña',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword ? Icons.visibility_off : Icons.visibility,
                  ),
                ),
              ),
              validator: (value) => value == null || value.length < 6
                  ? 'Usa al menos 6 caracteres'
                  : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ],
            const SizedBox(height: 15),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_creating ? 'Crear cuenta' : 'Iniciar sesión'),
              ),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _creating = !_creating;
                      _error = null;
                    }),
              child: Text(
                _creating
                    ? 'Ya tengo una cuenta · Iniciar sesión'
                    : '¿Nuevo en GameVault? Crear cuenta',
              ),
            ),
            Text(
              widget.authService is DemoAuthService
                  ? 'Modo demostración · correo válido y contraseña de 6+ caracteres'
                  : 'Acceso con la cuenta registrada en Firebase',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 10),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
    ],
  );
}

String _money(double amount) => '\$${amount.toStringAsFixed(2)}';

IconData _gameIcon(String genre) => switch (genre) {
  'Acción' => Icons.bolt_rounded,
  'Carreras' => Icons.directions_car_filled_rounded,
  'RPG' => Icons.shield_moon_rounded,
  _ => Icons.explore_rounded,
};
