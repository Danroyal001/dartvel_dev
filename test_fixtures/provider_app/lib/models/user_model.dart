import 'package:flutter/foundation.dart';

/// User model with async loading simulation
class UserModel extends ChangeNotifier {
  String? _name;
  String? _email;
  bool _isLoading = false;
  String? _error;

  String? get name => _name;
  String? get email => _email;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isLoggedIn => _name != null;

  Future<void> loadUser() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    // Simulate API call
    await Future.delayed(const Duration(seconds: 1));

    _name = 'John Doe';
    _email = 'john@example.com';
    _isLoading = false;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    await Future.delayed(const Duration(seconds: 1));

    if (email == 'test@test.com' && password == 'password') {
      _name = 'Test User';
      _email = email;
    } else {
      _error = 'Invalid credentials';
    }

    _isLoading = false;
    notifyListeners();
  }

  void logout() {
    _name = null;
    _email = null;
    notifyListeners();
  }
}