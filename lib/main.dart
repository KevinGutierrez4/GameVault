import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'firebase_options.dart';
import 'screens/storefront.dart';
import 'services/auth_service.dart';
import 'services/game_repository.dart';
import 'services/gaming_data_service.dart';

const _useFirebase = bool.fromEnvironment(
  'FIREBASE_ENABLED',
  defaultValue: true,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox<dynamic>('gamevault_local');

  AuthService authService = DemoAuthService();
  GameRepository gameRepository = DemoGameRepository();

  if (_useFirebase) {
    await Firebase.initializeApp(options: gameVaultFirebaseOptions);
    authService = FirebaseAuthService(FirebaseAuth.instance);
    gameRepository = FirestoreGameRepository(FirebaseFirestore.instance);
  }

  runApp(
    GameVaultApp(
      authService: authService,
      gameRepository: gameRepository,
      gamingService: GamingDataService(),
    ),
  );
}

class GameVaultApp extends StatelessWidget {
  const GameVaultApp({
    super.key,
    required this.authService,
    required this.gameRepository,
    required this.gamingService,
  });

  final AuthService authService;
  final GameRepository gameRepository;
  final GamingDataService gamingService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GameVault',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0D0F17),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B6CFF),
          brightness: Brightness.dark,
          surface: const Color(0xFF151823),
        ),
        fontFamily: 'Roboto',
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF191D2A),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: Storefront(
        authService: authService,
        gameRepository: gameRepository,
        games: const [],
        gamingService: gamingService,
      ),
    );
  }
}
