import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists Word-to-PDF user configuration (custom ConvertAPI token, optional
/// custom Gotenberg/Proxy server URL, anonymous device ID, and daily quota
/// counter for the default ConvertAPI key).
class WordToPdfPreferences extends ChangeNotifier {
  WordToPdfPreferences({
    DateTime Function()? clock,
    this.dailyDefaultLimit = defaultDailyConvertApiLimit,
  }) : _clock = clock ?? DateTime.now;

  static const int defaultDailyConvertApiLimit = 3;

  static const String _customConvertApiTokenKey =
      'privytools_word_pdf_custom_convertapi_token';
  static const String _customGotenbergUrlKey =
      'privytools_word_pdf_custom_gotenberg_url';
  static const String _quotaDateKey = 'privytools_word_pdf_quota_date';
  static const String _quotaCountKey = 'privytools_word_pdf_quota_count';
  static const String _anonymousDeviceIdKey =
      'privytools_word_pdf_anon_device_id';

  /// Shared singleton used when no instance is injected explicitly.
  static final WordToPdfPreferences instance = WordToPdfPreferences();

  final DateTime Function() _clock;
  final int dailyDefaultLimit;

  bool _loaded = false;
  String _customConvertApiToken = '';
  String _customGotenbergUrl = '';
  String _quotaDate = '';
  int _quotaUsedToday = 0;
  String _anonymousDeviceId = '';

  bool get isLoaded => _loaded;

  /// User-configured ConvertAPI token (empty means use PrivyTools default API).
  String get customConvertApiToken => _customConvertApiToken;

  /// Whether the user has configured their own ConvertAPI token in Settings.
  bool get hasCustomConvertApiToken => _customConvertApiToken.trim().isNotEmpty;

  /// Optional custom Gotenberg / Proxy server URL configured by the user.
  String get customGotenbergUrl => _customGotenbergUrl;

  bool get hasCustomGotenbergUrl => _customGotenbergUrl.trim().isNotEmpty;

  /// Anonymous random per-install ID used only for server-side rate limiting.
  String get anonymousDeviceId => _anonymousDeviceId;

  /// Number of default-API ConvertAPI conversions used today.
  int get defaultApiUsedToday {
    _normalizeQuotaForTodayInMemory();
    return _quotaUsedToday;
  }

  /// Remaining default-API ConvertAPI conversions available today.
  int get defaultApiRemainingToday {
    final remaining = dailyDefaultLimit - defaultApiUsedToday;
    return remaining < 0 ? 0 : remaining;
  }

  /// True when the daily default ConvertAPI limit has been reached and no
  /// custom user token is active.
  bool get isDefaultApiDailyLimitReached =>
      !hasCustomConvertApiToken && defaultApiRemainingToday <= 0;

  /// Masked display version of the custom token so secrets are never shown in full.
  String get maskedCustomToken {
    final token = _customConvertApiToken.trim();
    if (token.isEmpty) return '';
    if (token.length <= 8) return '••••••••';
    return '${token.substring(0, 4)}••••${token.substring(token.length - 4)}';
  }

  Future<void> load({bool force = false}) async {
    if (_loaded && !force) {
      _normalizeQuotaForTodayInMemory();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    _customConvertApiToken =
        (prefs.getString(_customConvertApiTokenKey) ?? '').trim();
    _customGotenbergUrl =
        (prefs.getString(_customGotenbergUrlKey) ?? '').trim();

    final today = _todayKey();
    final storedDate = prefs.getString(_quotaDateKey) ?? '';
    final storedCount = prefs.getInt(_quotaCountKey) ?? 0;

    if (storedDate == today && storedCount >= 0) {
      _quotaDate = storedDate;
      _quotaUsedToday = storedCount;
    } else {
      _quotaDate = today;
      _quotaUsedToday = 0;
      if (storedDate.isNotEmpty || storedCount != 0) {
        await prefs.setString(_quotaDateKey, today);
        await prefs.setInt(_quotaCountKey, 0);
      }
    }

    var deviceId = (prefs.getString(_anonymousDeviceIdKey) ?? '').trim();
    if (deviceId.isEmpty) {
      deviceId = _generateAnonymousId();
      await prefs.setString(_anonymousDeviceIdKey, deviceId);
    }
    _anonymousDeviceId = deviceId;

    _loaded = true;
    notifyListeners();
  }

  /// Saves a user's personal ConvertAPI token. Pass empty string to reset to default.
  Future<void> setCustomConvertApiToken(String rawToken) async {
    await load();
    final cleaned = rawToken.trim();
    final prefs = await SharedPreferences.getInstance();
    if (cleaned.isEmpty) {
      await prefs.remove(_customConvertApiTokenKey);
    } else {
      await prefs.setString(_customConvertApiTokenKey, cleaned);
    }
    _customConvertApiToken = cleaned;
    notifyListeners();
  }

  Future<void> clearCustomConvertApiToken() => setCustomConvertApiToken('');

  /// Saves an optional Gotenberg / Proxy server base URL (must be http/https).
  Future<void> setCustomGotenbergUrl(String rawUrl) async {
    await load();
    final cleaned = normalizeServerBaseUrl(rawUrl);
    final prefs = await SharedPreferences.getInstance();
    if (cleaned.isEmpty) {
      await prefs.remove(_customGotenbergUrlKey);
    } else {
      await prefs.setString(_customGotenbergUrlKey, cleaned);
    }
    _customGotenbergUrl = cleaned;
    notifyListeners();
  }

  Future<void> clearCustomGotenbergUrl() => setCustomGotenbergUrl('');

  /// Records one successful conversion using the default ConvertAPI key.
  /// Never called for user-supplied tokens or failed/cancelled conversions.
  Future<void> recordDefaultConvertApiUsage({int? serverReportedUsed}) async {
    await load();
    final today = _todayKey();
    if (_quotaDate != today) {
      _quotaDate = today;
      _quotaUsedToday = 0;
    }

    final nextUsed = serverReportedUsed != null && serverReportedUsed > _quotaUsedToday
        ? serverReportedUsed
        : _quotaUsedToday + 1;
    _quotaUsedToday = nextUsed;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_quotaDateKey, _quotaDate);
    await prefs.setInt(_quotaCountKey, _quotaUsedToday);
    notifyListeners();
  }

  /// Synchronizes local daily counter if the server reports that quota is exhausted.
  Future<void> markDefaultConvertApiExhausted() async {
    await recordDefaultConvertApiUsage(serverReportedUsed: dailyDefaultLimit);
  }

  void _normalizeQuotaForTodayInMemory() {
    final today = _todayKey();
    if (_quotaDate != today) {
      _quotaDate = today;
      _quotaUsedToday = 0;
    }
  }

  String _todayKey() {
    final now = _clock();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String normalizeServerBaseUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool isValidHttpUrl(String raw) {
    final normalized = normalizeServerBaseUrl(raw);
    if (normalized.isEmpty) return false;
    final uri = Uri.tryParse(normalized);
    if (uri == null) return false;
    return (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  static String _generateAnonymousId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
