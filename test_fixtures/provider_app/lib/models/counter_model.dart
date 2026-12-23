import 'package:flutter/foundation.dart';

/// A simple counter model using ChangeNotifier
class CounterModel extends ChangeNotifier {
  int _count = 0;
  int _step = 1;

  int get count => _count;
  int get step => _step;

  void increment() {
    _count += _step;
    notifyListeners();
  }

  void decrement() {
    _count -= _step;
    notifyListeners();
  }

  void setStep(int step) {
    _step = step;
    notifyListeners();
  }

  void reset() {
    _count = 0;
    notifyListeners();
  }
}