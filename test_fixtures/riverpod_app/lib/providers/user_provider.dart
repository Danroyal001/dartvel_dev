import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';

/// User state
class UserState {
  final String? name;
  final String? email;
  final bool isLoading;
  final String? error;

  const UserState({
    this.name,
    this.email,
    this.isLoading = false,
    this.error,
  });

  bool get isLoggedIn => name != null;

  UserState copyWith({
    String? name,
    String? email,
    bool? isLoading,
    String? error,
  }) {
    return UserState(
      name: name ?? this.name,
      email: email ?? this.email,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }
}

/// User notifier
class UserNotifier extends StateNotifier<UserState> {
  UserNotifier() : super(const UserState());

  Future<void> loadUser() async {
    state = state.copyWith(isLoading: true, error: null);

    // Simulate API call
    await Future.delayed(const Duration(seconds: 1));

    state = state.copyWith(
      name: 'Jane Smith',
      email: 'jane@example.com',
      isLoading: false,
    );
  }

  Future<void> login(String email, String password) async {
    state = state.copyWith(isLoading: true, error: null);

    await Future.delayed(const Duration(seconds: 1));

    if (email == 'test@test.com' && password == 'password') {
      state = state.copyWith(
        name: 'Test User',
        email: email,
        isLoading: false,
      );
    } else {
      state = state.copyWith(
        isLoading: false,
        error: 'Invalid credentials',
      );
    }
  }

  void logout() {
    state = const UserState();
  }
}

/// User provider
final userProvider = StateNotifierProvider<UserNotifier, UserState>((ref) {
  return UserNotifier();
});