import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/game.dart';
import '../services/auth_service.dart';
import '../services/game_repository.dart';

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
  });
  final AuthService authService;
  final GameRepository gameRepository;
  final List<Game> games;

  @override
  State<Storefront> createState() => _StorefrontState();
}

class _StorefrontState extends State<Storefront> {
  int _tab = 0;
  String _category = 'Todos';
  String _query = '';
  final _searchController = TextEditingController();
  final Map<String, int> _cart = {};
  bool _loading = false;
  String? _error;
  String? _email;
  List<Game> _games = [];

  @override
  void initState() {
    super.initState();
    _games = widget.games;
    _email = widget.authService.currentEmail;
    _refreshGames();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshGames() async {
    try {
      final games = await widget.gameRepository.fetchGames();
      if (!mounted) return;
      setState(() {
        _games = games;
        _error = games.isEmpty
            ? 'La colección games está vacía. Sigue README.md para cargar el catálogo.'
            : null;
      });
    } catch (error) {
      if (mounted)
        setState(
          () => _error =
              'Catálogo de demostración: no se pudo conectar a la nube.',
        );
    }
  }

  int get _cartCount => _cart.values.fold(0, (sum, count) => sum + count);
  List<Game> get _cartGames =>
      _cart.keys.map((id) => _games.firstWhere((g) => g.id == id)).toList();
  double get _total => _cart.entries.fold(
    0,
    (sum, entry) =>
        sum + _games.firstWhere((g) => g.id == entry.key).price * entry.value,
  );

  void _addToCart(Game game) {
    setState(
      () => _cart.update(game.id, (count) => count + 1, ifAbsent: () => 1),
    );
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
  }

  Future<void> _openLogin() async {
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _LoginDialog(authService: widget.authService),
    );
    if (result != null && mounted) {
      setState(() => _email = result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Sesión iniciada como $result')));
    }
  }

  Future<void> _signOut() async {
    await widget.authService.signOut();
    if (mounted) setState(() => _email = null);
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

  List<Game> get _filteredGames => _games.where((game) {
    final categoryMatch = _category == 'Todos' || game.genre == _category;
    final q = _query.trim().toLowerCase();
    final queryMatch =
        q.isEmpty ||
        game.title.toLowerCase().contains(q) ||
        game.genre.toLowerCase().contains(q);
    return categoryMatch && queryMatch;
  }).toList();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: IndexedStack(
        index: _tab,
        children: [_buildHome(), _buildCart(), _buildAccount()],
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
            label: 'Tienda',
          ),
          NavigationDestination(
            icon: _NavCartIcon(count: _cartCount),
            selectedIcon: _NavCartIcon(count: _cartCount, selected: true),
            label: 'Carrito',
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
        tooltip: 'Buscar',
        onPressed: () {
          setState(() => _tab = 0);
          FocusScope.of(context).requestFocus(FocusNode());
        },
        icon: const Icon(Icons.search_rounded),
      ),
      IconButton(
        tooltip: 'Carrito',
        onPressed: () => setState(() => _tab = 1),
        icon: Badge(
          isLabelVisible: _cartCount > 0,
          label: Text('$_cartCount'),
          child: const Icon(Icons.shopping_bag_outlined),
        ),
      ),
      if (MediaQuery.sizeOf(context).width < 520)
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: IconButton(
            tooltip: _email == null ? 'Iniciar sesión' : 'Mi cuenta',
            onPressed: _email == null
                ? _openLogin
                : () => setState(() => _tab = 2),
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
                : () => setState(() => _tab = 2),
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
    final filtered = _filteredGames;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth > 1200
            ? 1160.0
            : constraints.maxWidth;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Center(
            child: SizedBox(
              width: maxWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HeroBanner(
                    onExplore: () =>
                        FocusScope.of(context).requestFocus(FocusNode()),
                  ),
                  const SizedBox(height: 30),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Encuentra tu próxima aventura',
                              style: TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.5,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Juegos seleccionados para cada tipo de jugador.',
                              style: TextStyle(color: _muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: 'Buscar juegos o géneros',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children:
                          ['Todos', 'Acción', 'Aventura', 'RPG', 'Carreras']
                              .map(
                                (category) => Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(category),
                                    selected: _category == category,
                                    onSelected: (_) =>
                                        setState(() => _category = category),
                                  ),
                                ),
                              )
                              .toList(),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 50),
                      child: Center(
                        child: Text(
                          'No encontramos juegos con esa búsqueda.',
                          style: TextStyle(color: _muted),
                        ),
                      ),
                    ),
                  LayoutBuilder(
                    builder: (context, gridConstraints) {
                      final width = gridConstraints.maxWidth;
                      final columns = width >= 900
                          ? 4
                          : width >= 620
                          ? 3
                          : width >= 380
                          ? 2
                          : 1;
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: columns == 1 ? 1.4 : .72,
                        ),
                        itemBuilder: (context, index) => _GameCard(
                          game: filtered[index],
                          onTap: () => _showGame(filtered[index]),
                          onAdd: () => _addToCart(filtered[index]),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  const _TrustStrip(),
                ],
              ),
            ),
          ),
        );
      },
    );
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

  Widget _buildAccount() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: _email == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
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
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Inicia sesión para confirmar pedidos y mantener tu actividad organizada.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _openLogin,
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Iniciar sesión'),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 42,
                      backgroundColor: _violet.withValues(alpha: .2),
                      child: const Icon(
                        Icons.person_rounded,
                        size: 42,
                        color: _violet,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Sesión activa',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(_email!, style: const TextStyle(color: _muted)),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _panel,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: _mint),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              widget.authService is DemoAuthService
                                  ? 'La sesión de demostración se guarda solo durante esta ejecución.'
                                  : 'Tu cuenta está conectada con Firebase Authentication.',
                              style: TextStyle(color: _muted, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: _signOut,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
        ),
      ),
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
    required this.onAdd,
  });
  final Game game;
  final VoidCallback onTap;
  final VoidCallback onAdd;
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
          Expanded(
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
                        _money(game.price),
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
                        tooltip: 'Agregar al carrito',
                        padding: EdgeInsets.zero,
                        onPressed: onAdd,
                        icon: const Icon(Icons.add_rounded, size: 19),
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
  Widget build(BuildContext context) => Container(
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
    child: Stack(
      children: [
        Positioned(
          right: -16,
          bottom: -22,
          child: Icon(
            IconData(game.icon, fontFamily: 'MaterialIcons'),
            size: 142,
            color: Colors.white.withValues(alpha: .15),
          ),
        ),
        Positioned(
          left: 13,
          bottom: 13,
          child: Container(
            width: 30,
            height: 3,
            decoration: BoxDecoration(
              color: _mint,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ),
      ],
    ),
  );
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
                        _money(game.price),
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
                '${game.genre} · ${_money(game.price)}',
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
        _TrustItem(icon: Icons.lock_outline_rounded, text: 'Compra segura'),
        _TrustItem(icon: Icons.bolt_rounded, text: 'Entrega digital'),
        _TrustItem(icon: Icons.support_agent_rounded, text: 'Soporte gamer'),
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
