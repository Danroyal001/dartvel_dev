import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Counter state using Riverpod
class CounterState {
  final int count;
  final int step;

  const CounterState({this.count = 0, this.step = 1});

  CounterState copyWith({int? count, int? step}) {
    return CounterState(
      count: count ?? this.count,
      step: step ?? this.step,
    );
  }
}

/// Counter notifier using Riverpod
class CounterNotifier extends StateNotifier<CounterState> {
  CounterNotifier() : super(const CounterState());

  void increment() => state = state.copyWith(count: state.count + state.step);
  void decrement() => state = state.copyWith(count: state.count - state.step);
  void setStep(int step) => state = state.copyWith(step: step);
  void reset() => state = const CounterState();
}

/// Counter provider
final counterProvider = StateNotifierProvider<CounterNotifier, CounterState>((ref) {
  return CounterNotifier();
});