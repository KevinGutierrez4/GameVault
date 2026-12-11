import 'package:firebase_auth/firebase_auth.dart';

abstract interface class AuthService {
  String? get currentEmail;
  String? get currentUserId;
  String? get currentDisplayName;
  Future<String> signIn(String email, String password);
  Future<String> createAccount(String email, String password);
  Future<void> updateDisplayName(String name);
  Future<void> signOut();
}

class DemoAuthService implements AuthService {
  String? _email;
  String? _displayName;

  @override
  String? get currentEmail => _email;

  @override
  String? get currentUserId => _email;

  @override
  String? get currentDisplayName => _displayName;

  @override
  Future<String> signIn(String email, String password) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!email.contains('@') || password.length < 6) {
      throw const FormatException(
        'Ingresa un correo válido y una contraseña de 6 caracteres o más.',
      );
    }
    _email = email.trim();
    return _email!;
  }

  @override
  Future<String> createAccount(String email, String password) =>
      signIn(email, password);

  @override
  Future<void> updateDisplayName(String name) async {
    _displayName = name;
  }

  @override
  Future<void> signOut() async {
    _email = null;
    _displayName = null;
  }
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService(this._auth);
  final FirebaseAuth _auth;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  String? get currentUserId => _auth.currentUser?.uid;

  @override
  String? get currentDisplayName => _auth.currentUser?.displayName;

  @override
  Future<String> signIn(String email, String password) async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    return result.user?.email ?? email;
  }

  @override
  Future<String> createAccount(String email, String password) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    return result.user?.email ?? email;
  }

  @override
  Future<void> updateDisplayName(String name) async {
    await _auth.currentUser?.updateDisplayName(name);
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
