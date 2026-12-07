import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'models/game.dart';
import 'screens/storefront.dart';
import 'services/auth_service.dart';
import 'services/game_repository.dart';

const _useFirebase = bool.fromEnvironment(
  'FIREBASE_ENABLED',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AuthService authService = DemoAuthService();
  GameRepository gameRepository = DemoGameRepository();

  if (_useFirebase) {
    const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
    const appId = String.fromEnvironment('FIREBASE_APP_ID');
    const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
    const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
    if ([apiKey, appId, senderId, projectId].any((value) => value.isEmpty)) {
      throw StateError(
        'Configura las variables Firebase en la línea de ejecución. Revisa README.md.',
      );
    }
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: senderId,
        projectId: projectId,
        authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
        storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
      ),
    );
    authService = FirebaseAuthService(FirebaseAuth.instance);
    gameRepository = FirestoreGameRepository(FirebaseFirestore.instance);
  }

  runApp(
    GameVaultApp(authService: authService, gameRepository: gameRepository),
  );
}

class GameVaultApp extends StatelessWidget {
  const GameVaultApp({
    super.key,
    required this.authService,
    required this.gameRepository,
  });

  final AuthService authService;
  final GameRepository gameRepository;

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
        games: demoGames,
      ),
    );
  }
}
