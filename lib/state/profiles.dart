/// Profiles with passcodes (FEATURES.md, "Profiles + passcode") and the debug
/// log (FEATURES.md, "Debug logs / playback diagnostics").
library;

import 'stores.dart';

/// One profile: its own settings (a future separation — today the passcode
/// gate is the feature) and the PIN that guards it.
class Profile {
  const Profile({required this.id, required this.name, this.passcode});

  final String id;
  final String name;

  /// A 4-6 digit code, or null for an open profile.
  final String? passcode;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'passcode': passcode};
}

/// The profiles, persisted. The first one is the default; the passcode gate
/// is the app's lock screen (the settings screen offers the switch).
class ProfileStore {
  ProfileStore._();
  static final ProfileStore instance = ProfileStore._();

  final _listeners = <void Function()>[];
  List<Profile> _profiles = const [
    Profile(id: 'default', name: 'Main'),
  ];
  String _current = 'default';
  bool _loaded = false;

  List<Profile> get profiles => _profiles;
  String get currentId => _current;

  Profile get current =>
      _profiles.firstWhere((p) => p.id == _current, orElse: () => _profiles.first);

  void addListener(void Function() l) => _listeners.add(l);

  void _notify() {
    for (final l in _listeners) {
      l();
    }
  }

  Future<void> restore() async {
    if (_loaded) return;
    _loaded = true;
    final stored = await AppStores.profiles.read();
    if (stored != null) {
      final list = stored['profiles'] as List<Object?>?;
      if (list != null) {
        _profiles = [
          for (final p in list)
            if (p is Map<String, Object?>)
              Profile(
                id: p['id'] as String? ?? 'default',
                name: p['name'] as String? ?? 'Profile',
                passcode: p['passcode'] as String?,
              ),
        ];
        if (_profiles.isEmpty) {
          _profiles = const [Profile(id: 'default', name: 'Main')];
        }
      }
      _current = stored['current'] as String? ?? _profiles.first.id;
    }
    _notify();
  }

  Future<void> _save() async => AppStores.profiles.writeMap({
        'profiles': [for (final p in _profiles) p.toJson()],
        'current': _current,
      });

  Future<void> create(String name, {String? passcode}) async {
    final profile = Profile(
      id: 'p-${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Profile' : name.trim(),
      passcode: _cleanPasscode(passcode),
    );
    _profiles = [..._profiles, profile];
    await _save();
    _notify();
  }

  Future<void> setPasscode(Profile profile, String? passcode) async {
    _profiles = [
      for (final p in _profiles)
        p.id == profile.id ? Profile(id: p.id, name: p.name, passcode: _cleanPasscode(passcode)) : p,
    ];
    await _save();
    _notify();
  }

  Future<void> remove(Profile profile) async {
    if (_profiles.length <= 1) return;
    _profiles = _profiles.where((p) => p.id != profile.id).toList();
    if (_current == profile.id) _current = _profiles.first.id;
    await _save();
    _notify();
  }

  Future<void> switchTo(Profile profile) async {
    if (!_profiles.any((p) => p.id == profile.id)) return;
    _current = profile.id;
    await _save();
    _notify();
  }

  String? _cleanPasscode(String? code) {
    if (code == null) return null;
    final digits = code.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 4 ? digits : null;
  }
}

/// A bounded ring of log lines, shown on the diagnostics screen and kept
/// across restarts in the log store's tail.
class DebugLog {
  DebugLog._();
  static final DebugLog instance = DebugLog._();

  static const _capacity = 400;

  final List<String> _lines = [];
  final _listeners = <void Function()>[];
  bool _loaded = false;

  List<String> get lines => List.unmodifiable(_lines);

  void addListener(void Function() l) => _listeners.add(l);

  void log(String line) {
    final stamped =
        '${DateTime.now().toIso8601String().substring(11, 19)} $line';
    _lines.add(stamped);
    if (_lines.length > _capacity) {
      _lines.removeRange(0, _lines.length - _capacity);
    }
    _notify();
    if (_loaded) {
      AppStores.logs.writeList([for (final l in _lines) l]);
    }
  }

  Future<void> restore() async {
    if (_loaded) return;
    _loaded = true;
    final stored = await AppStores.logs.readList();
    if (stored != null) {
      _lines.addAll(stored.whereType<String>());
    }
    _notify();
  }

  Future<void> clear() async {
    _lines.clear();
    await AppStores.logs.writeList(const []);
    _notify();
  }

  void _notify() {
    for (final l in _listeners) {
      l();
    }
  }
}
