import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../features/auth/auth_service.dart';

class AppState extends ChangeNotifier {
  final AuthService _authService = AuthService();

  StreamSubscription<User?>? _authSubscription;
  User? _user;
  bool _isLoading = true;

  User? get user => _user;
  bool get isLoading => _isLoading;

  Future<void> initialize() async {
    _authSubscription = _authService.authStateChanges.listen((user) {
      _user = user;
      _isLoading = false;
      notifyListeners();
    });
  }

  Future<void> signOut() => _authService.signOut();

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
