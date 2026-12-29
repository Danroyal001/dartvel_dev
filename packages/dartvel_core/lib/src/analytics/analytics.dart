// Analytics integration - Firebase/Mixpanel/etc
abstract class AnalyticsProvider {
  Future<void> logEvent(String name, [Map<String, Object>? parameters]);
  Future<void> setUserId(String? userId);
  Future<void> setUserProperty(String name, String value);
  Future<void> logScreenView(String screenName, {String? screenClass});
}

/// Analytics manager supporting multiple providers
class Analytics {
  static final List<AnalyticsProvider> _providers = [];

  static void register(AnalyticsProvider provider) {
    _providers.add(provider);
  }

  static void clear() {
    _providers.clear();
  }

  /// The providers registered. Studio's Entitlements screen reads them: only
  /// a [LocalAnalyticsProvider] keeps the events it was given.
  static List<AnalyticsProvider> get providers =>
      List<AnalyticsProvider>.unmodifiable(_providers);

  static List<AnalyticsProvider> _configuredProviders() {
    if (_providers.isEmpty) {
      throw StateError(
        'No analytics provider registered. Configure an analytics adapter before emitting telemetry.',
      );
    }
    return List<AnalyticsProvider>.unmodifiable(_providers);
  }

  static Future<void> logEvent(String name,
      [Map<String, Object>? parameters]) async {
    for (final provider in _configuredProviders()) {
      await provider.logEvent(name, parameters);
    }
  }

  static Future<void> setUserId(String? userId) async {
    for (final provider in _configuredProviders()) {
      await provider.setUserId(userId);
    }
  }

  static Future<void> setUserProperty(String name, String value) async {
    for (final provider in _configuredProviders()) {
      await provider.setUserProperty(name, value);
    }
  }

  static Future<void> logScreenView(String screenName,
      {String? screenClass}) async {
    for (final provider in _configuredProviders()) {
      await provider.logScreenView(screenName, screenClass: screenClass);
    }
  }

  // Common events
  static Future<void> logLogin(String method) =>
      logEvent('login', {'method': method});

  static Future<void> logSignUp(String method) =>
      logEvent('sign_up', {'method': method});

  static Future<void> logPurchase({
    required double value,
    required String currency,
    String? transactionId,
  }) =>
      logEvent('purchase', {
        'value': value,
        'currency': currency,
        if (transactionId != null) 'transaction_id': transactionId,
      });

  static Future<void> logShare({required String itemId, String? method}) =>
      logEvent('share', {
        'item_id': itemId,
        if (method != null) 'method': method,
      });
}

class AnalyticsEvent {
  final String name;
  final Map<String, Object> parameters;
  final DateTime timestamp;

  const AnalyticsEvent(this.name, this.parameters, this.timestamp);
}

/// In-memory analytics provider for local development and tests.
class LocalAnalyticsProvider implements AnalyticsProvider {
  final List<AnalyticsEvent> events = [];
  final Map<String, String> userProperties = {};
  String? userId;

  @override
  Future<void> logEvent(String name, [Map<String, Object>? parameters]) async {
    events.add(AnalyticsEvent(
        name, Map.unmodifiable(parameters ?? {}), DateTime.now()));
  }

  @override
  Future<void> setUserId(String? userId) async {
    this.userId = userId;
  }

  @override
  Future<void> setUserProperty(String name, String value) async {
    userProperties[name] = value;
  }

  @override
  Future<void> logScreenView(String screenName, {String? screenClass}) async {
    await logEvent('screen_view', {
      'screen_name': screenName,
      if (screenClass != null) 'screen_class': screenClass,
    });
  }
}

@Deprecated('Use LocalAnalyticsProvider instead.')
typedef DebugAnalyticsProvider = LocalAnalyticsProvider;
