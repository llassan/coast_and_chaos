import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

/// Engine, horn and traffic sounds.
///
/// Every call is safe when audio is unavailable (unit tests, a device
/// without output): the class just stays silent.
class GameAudio {
  GameAudio._();
  static final GameAudio instance = GameAudio._();

  final _rng = Random();
  Future<void>? _init;
  bool _ready = false;

  AudioSource? _idle, _load, _horn, _scooter, _truck;
  SoundHandle? _idleH, _loadH, _hornH;
  double _trafficCooldown = 0;

  /// Global mute, set from the saved preference.
  bool muted = false;

  bool get ready => _ready;

  Future<void> init() => _init ??= _doInit();

  Future<void> _doInit() async {
    try {
      final s = SoLoud.instance;
      if (!s.isInitialized) await s.init(bufferSize: 1024);
      _idle = await s.loadAsset('assets/sounds/engine_idle.wav');
      _load = await s.loadAsset('assets/sounds/engine_load.wav');
      _horn = await s.loadAsset('assets/sounds/horn_car.wav');
      _scooter = await s.loadAsset('assets/sounds/horn_scooter.wav');
      _truck = await s.loadAsset('assets/sounds/horn_truck.wav');
      _ready = true;
      debugPrint('GameAudio: ready');
    } catch (e) {
      _ready = false; // stay silent
      debugPrint('GameAudio: unavailable ($e)');
    }
  }

  SoLoud get _s => SoLoud.instance;

  void _engineOn() {
    if (_idleH != null) return;
    _idleH = _s.play(_idle!, looping: true, volume: 0);
    _loadH = _s.play(_load!, looping: true, volume: 0);
  }

  /// Call every frame while driving.
  ///
  /// [rpmRatio] is engine speed relative to 1500 rpm (the recording),
  /// [throttle] 0..1, [hornHeld] whether the player's horn is sounding.
  void update({
    required double dt,
    required double rpmRatio,
    required double throttle,
    required bool hornHeld,
  }) {
    if (!_ready) return;
    _trafficCooldown -= dt;
    try {
      _engineOn();
      final speed = rpmRatio.clamp(0.55, 3.2);
      _s.setRelativePlaySpeed(_idleH!, speed);
      _s.setRelativePlaySpeed(_loadH!, speed);
      final m = muted ? 0.0 : 1.0;
      // Off throttle you hear the smooth idle tone; on throttle the rougher
      // load loop takes over and gets louder with revs.
      final rev = ((rpmRatio - 0.6) / 2.6).clamp(0.0, 1.0);
      _s.setVolume(_idleH!, m * (0.30 + 0.15 * rev) * (1 - 0.75 * throttle));
      _s.setVolume(_loadH!, m * (0.18 + 0.32 * rev) * (0.15 + 0.85 * throttle));

      final wantHorn = hornHeld && !muted;
      if (wantHorn && _hornH == null) {
        _hornH = _s.play(_horn!, looping: true, volume: 0.6);
      } else if (!wantHorn && _hornH != null) {
        final h = _hornH!;
        _hornH = null;
        _s.fadeVolume(h, 0, const Duration(milliseconds: 40));
        _s.scheduleStop(h, const Duration(milliseconds: 60));
      }
    } catch (_) {
      // A dropped frame of audio is better than a crash.
    }
  }

  /// Another vehicle honks. [big] trucks and buses sound deep.
  void trafficHorn({bool big = false}) {
    if (!_ready || muted || _trafficCooldown > 0) return;
    _trafficCooldown = 0.25;
    try {
      final h = _s.play(
        big ? _truck! : _scooter!,
        volume: big ? 0.4 : 0.3,
        pan: _rng.nextDouble() * 1.2 - 0.6,
      );
      _s.setRelativePlaySpeed(h, 0.9 + _rng.nextDouble() * 0.2);
    } catch (_) {}
  }

  /// Silence engine and horn (leaving the drive screen, pausing).
  void stopDriving() {
    if (!_ready) return;
    for (final h in [_idleH, _loadH, _hornH]) {
      if (h == null) continue;
      try {
        _s.fadeVolume(h, 0, const Duration(milliseconds: 80));
        _s.scheduleStop(h, const Duration(milliseconds: 100));
      } catch (_) {}
    }
    _idleH = _loadH = _hornH = null;
  }
}
