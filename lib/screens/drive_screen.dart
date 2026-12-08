import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../game/cars.dart';
import '../game/city/city_painter.dart';
import '../game/city/city_world.dart';
import '../game/cockpit/cockpit_painter.dart';
import '../game/cockpit/cockpit_world.dart';
import '../game/audio.dart';
import '../game/tilt.dart';
import '../game/coast/coast_painter.dart';
import '../game/coast/coast_world.dart';
import '../state/progress.dart';
import '../widgets/premium_sheet.dart';

class DriveScreen extends StatefulWidget {
  const DriveScreen({
    super.key,
    required this.car,
    required this.initialView,
    this.road = CockpitRoad.ghat,
  });
  final CarSpec car;
  final DriveView initialView;

  /// Which road the driver's-seat view shows.
  final CockpitRoad road;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final CityWorld city = CityWorld(widget.car);
  late final CoastWorld coast = CoastWorld(widget.car);
  late final CockpitWorld cockpit = CockpitWorld(widget.car, widget.road);
  final input = DriveInput();
  final frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  late DriveView view = widget.initialView;
  bool paused = false;
  bool showHint = false;
  double _savedCity = 0, _savedCoast = 0, _savedHighway = 0;
  final _focus = FocusNode();

  final tilt = TiltSteering();
  bool tiltOn = false;
  bool _tiltLaneHeld = false;
  double _tiltWait = 0; // seconds waited for a first sensor reading

  final audio = GameAudio.instance;
  double _throttle = 0;
  double _hornTimer = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick)..start();
    audio.init();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final progress = ProgressScope.of(context);
      audio.muted = !progress.soundOn;
      _setTilt(progress.tiltSteering, save: false);
      if (!progress.controlsHintSeen) {
        setState(() => showHint = true);
        progress.controlsHintSeen = true;
        Future.delayed(const Duration(seconds: 6), () {
          if (mounted) setState(() => showHint = false);
        });
      }
    });
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (paused) {
      audio.stopDriving();
      return;
    }
    final step = min(dt, 1 / 30);
    _updateTilt(step);
    // Keep the horn sounding while held, and for a short blast on a tap.
    if (input.horn || input.hornTapped) _hornTimer = 0.22;
    final List<String> events;
    switch (view) {
      case DriveView.topDown:
        city.update(step, input);
        events = city.events;
      case DriveView.side:
        coast.update(step, input);
        events = coast.events;
      case DriveView.cockpit:
        cockpit.update(step, input);
        events = cockpit.events;
    }
    for (final e in events) {
      switch (e) {
        case 'bump':
          HapticFeedback.mediumImpact();
        case 'horn':
        case 'lane':
          HapticFeedback.selectionClick();
        case 'honk':
          audio.trafficHorn();
        case 'honk_big':
          audio.trafficHorn(big: true);
        case 'landmark':
          HapticFeedback.lightImpact();
      }
    }
    events.clear();
    _updateSound(step);
    frame.value++;
  }

  /// Engine note follows RPM; top-down and side views fake a gearbox from
  /// road speed since their worlds have no engine model.
  void _updateSound(double dt) {
    _hornTimer -= dt;
    _throttle += ((input.gas ? 1.0 : 0.0) - _throttle) * min(1, dt * 6);
    final double rpm;
    if (view == DriveView.cockpit) {
      rpm = cockpit.rpm;
    } else {
      final kmh = view == DriveView.topDown ? city.speedKmh : coast.speedKmh;
      if (kmh < 2) {
        rpm = 900 + 700 * _throttle;
      } else {
        final gearSpan = max(20.0, widget.car.maxKmh / 4);
        final inGear = (kmh / gearSpan) % 1.0;
        rpm = 1500 + inGear * 3200 + 400 * _throttle;
      }
    }
    audio.update(
      dt: dt,
      rpmRatio: rpm / 1500,
      throttle: _throttle,
      hornHeld: _hornTimer > 0,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !paused) {
      setState(() => paused = true);
    }
  }

  void _toggleSound() {
    final progress = ProgressScope.of(context);
    progress.soundOn = !progress.soundOn;
    setState(() => audio.muted = !progress.soundOn);
  }

  void _saveDistance() {
    final progress = ProgressScope.of(context);
    final c = city.distance * 0.1 / 1000, s = coast.distance * 0.1 / 1000;
    final h = cockpit.distance / 1000;
    progress.addDistance(
      cityKm: c - _savedCity,
      coastKm: s - _savedCoast,
      highwayKm: h - _savedHighway,
    );
    _savedCity = c;
    _savedCoast = s;
    _savedHighway = h;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    audio.stopDriving();
    tilt.stop();
    _ticker.dispose();
    frame.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setTilt(bool on, {bool save = true}) {
    if (save) ProgressScope.of(context).tiltSteering = on;
    input.left = input.right = false;
    _tiltWait = 0;
    on ? tilt.start() : tilt.stop();
    setState(() => tiltOn = on);
  }

  void _updateTilt(double dt) {
    if (!tiltOn) {
      input.tiltEnabled = false;
      return;
    }
    if (!tilt.hasData) {
      // No accelerometer (desktop, some simulators): fall back to buttons.
      _tiltWait += dt;
      if (_tiltWait > 1.5) {
        tilt.stop();
        setState(() => tiltOn = false);
      }
      return;
    }
    tilt.update(dt);
    input
      ..tiltEnabled = true
      ..tilt = tilt.value;
    // Side view has lanes, not a wheel: a firm tilt hops lanes.
    if (view == DriveView.side) {
      if (!_tiltLaneHeld && tilt.value.abs() > 0.45) {
        _tiltLaneHeld = true;
        if (tilt.value < 0) {
          input.leftTapped = true;
        } else {
          input.rightTapped = true;
        }
      } else if (tilt.value.abs() < 0.2) {
        _tiltLaneHeld = false;
      }
    }
  }

  void _switchView(DriveView to) {
    if (to == view) return;
    input.clear();
    setState(() => view = to);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final down = e is KeyDownEvent || e is KeyRepeatEvent;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyA) {
      input.left = down;
    } else if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.keyD) {
      input.right = down;
    } else if (k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.keyW) {
      if (view == DriveView.side) {
        input.left = down;
      } else {
        input.gas = down;
      }
    } else if (k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.keyS) {
      if (view == DriveView.side) {
        input.right = down;
      } else {
        input.brake = down;
      }
    } else if (k == LogicalKeyboardKey.space) {
      input.gas = down;
    } else if (k == LogicalKeyboardKey.keyH) {
      input.horn = down;
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final isCity = view == DriveView.topDown;
    final isCockpit = view == DriveView.cockpit;
    return PopScope(
      onPopInvokedWithResult: (_, _) => _saveDistance(),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  key: ValueKey(view),
                  painter: switch (view) {
                    DriveView.topDown => CityPainter(city, repaint: frame),
                    DriveView.side => CoastPainter(coast, repaint: frame),
                    DriveView.cockpit => CockpitPainter(
                      cockpit,
                      repaint: frame,
                    ),
                  },
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(child: _topBar(isCity)),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(child: _controls(isCity)),
              ),
              if (view == DriveView.side) _landmarkToast(),
              if (view == DriveView.side) _overtakeHint(),
              if (isCockpit) _gearBadge(),
              if (showHint) _hint(isCity),
              if (paused) _pauseMenu(),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- HUD

  Widget _topBar(bool isCity) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _roundButton(
            Icons.pause,
            'Pause',
            () => setState(() => paused = true),
          ),
          const SizedBox(width: 10),
          ValueListenableBuilder(
            valueListenable: frame,
            builder: (_, _, _) {
              final kmh = switch (view) {
                DriveView.topDown => city.speedKmh,
                DriveView.side => coast.speedKmh,
                DriveView.cockpit => cockpit.speedKmh,
              };
              final km = switch (view) {
                DriveView.topDown => city.distance * 0.1 / 1000,
                DriveView.side => coast.distance * 0.1 / 1000,
                DriveView.cockpit => cockpit.distance / 1000,
              };
              final bumps = isCity ? city.bumps : cockpit.bumps;
              return _glass(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      kmh.toStringAsFixed(0),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'km/h',
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                    const SizedBox(width: 14),
                    const Icon(Icons.route, color: Colors.white70, size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${km.toStringAsFixed(2)} km',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (view != DriveView.side) ...[
                      const SizedBox(width: 14),
                      const Icon(
                        Icons.car_crash,
                        color: Colors.white70,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$bumps',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const Spacer(),
          _lockedChip(Icons.nightlight_round, 'Night', 'weather_night'),
          const SizedBox(width: 6),
          _lockedChip(Icons.water_drop, 'Rain', 'weather_rain'),
          const SizedBox(width: 10),
          if (isCity) ...[
            _roundButton(
              city.rotateCamera ? Icons.navigation : Icons.explore,
              city.rotateCamera ? 'Camera: follow' : 'Camera: north up',
              () => setState(() => city.rotateCamera = !city.rotateCamera),
            ),
            const SizedBox(width: 8),
          ],
          _viewSwitch(isCity),
        ],
      ),
    );
  }

  Widget _viewSwitch(bool isCity) {
    Widget seg(String label, IconData icon, DriveView v) {
      final active = view == v;
      return Semantics(
        button: true,
        selected: active,
        label: '$label view',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _switchView(v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: active ? const Color(0xFFFF8F00) : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('Top-down', Icons.grid_view_rounded, DriveView.topDown),
          seg('Side', Icons.landscape_rounded, DriveView.side),
          seg('Driver', Icons.airline_seat_recline_normal, DriveView.cockpit),
        ],
      ),
    );
  }

  Widget _gearBadge() => Positioned(
    right: 18,
    top: 64,
    child: IgnorePointer(
      child: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: frame,
          builder: (_, _, _) => _glass(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  cockpit.speed < 0.2 ? 'N' : 'D${cockpit.gear}',
                  style: const TextStyle(
                    color: Color(0xFFFFC107),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 60,
                  child: LinearProgressIndicator(
                    value: (cockpit.rpm / 6500).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: Colors.white24,
                    color: cockpit.rpm > 5200
                        ? const Color(0xFFE53935)
                        : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _lockedChip(IconData icon, String label, String id) {
    return Semantics(
      button: true,
      label: '$label mode, premium',
      child: GestureDetector(
        onTap: () {
          setState(() => paused = true);
          showPremiumSheet(context, itemId: id, itemName: '$label mode').then((
            _,
          ) {
            if (mounted) setState(() => paused = false);
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black45,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: Colors.white60),
              const SizedBox(width: 2),
              const Icon(Icons.lock, size: 12, color: Color(0xFFFFC107)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glass(Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );

  Widget _roundButton(IconData icon, String tooltip, VoidCallback onTap) =>
      Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: Colors.black54,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      );

  Widget _landmarkToast() {
    return Positioned(
      top: 70,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: ValueListenableBuilder(
          valueListenable: frame,
          builder: (_, _, _) {
            final t = coast.landmarkToastTime;
            if (t <= 0 || coast.landmarkToast == null) {
              return const SizedBox.shrink();
            }
            final a = (min(t, 3.2 - t) / 0.4).clamp(0.0, 1.0);
            return Opacity(
              opacity: a,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.place,
                        color: Color(0xFF00838F),
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        coast.landmarkToast!,
                        style: const TextStyle(
                          color: Color(0xFF004D55),
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _overtakeHint() => Positioned(
    left: 16,
    bottom: 130,
    child: IgnorePointer(
      child: ValueListenableBuilder(
        valueListenable: frame,
        builder: (_, _, _) {
          if (coast.blockedTime < 0.6) {
            return const SizedBox.shrink();
          }
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black87,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              coast.lane == 0
                  ? 'Slow traffic ahead: tap ▲ to overtake'
                  : 'Oncoming traffic! Tap ▼ to pull back in',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _hint(bool isCity) => Positioned.fill(
    child: IgnorePointer(
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            switch (view) {
              DriveView.topDown =>
                '${tiltOn ? 'Tilt the phone like a steering wheel.' : 'Steer with ◀ ▶ on the left.'}\nGas and brake on the right. Hold brake to reverse.\nHonk your way through!',
              DriveView.side =>
                'Cruise with gas and brake.\n${tiltOn ? 'Tilt firmly left or right to change lanes.' : '▲ ▼ change lanes.'} Enjoy the view.',
              DriveView.cockpit =>
                '${tiltOn ? 'Tilt the phone like a steering wheel.' : 'Steer with ◀ ▶.'} Keep left, overtake on the right.\nWatch for scooters filtering past you.',
            },
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              height: 1.4,
              fontSize: 15,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _pauseMenu() {
    return Positioned.fill(
      child: Container(
        color: Colors.black54,
        child: Center(
          child: Container(
            width: 300,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1F27),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Paused',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFF8F00),
                    ),
                    onPressed: () => setState(() => paused = false),
                    child: const Text('Resume'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _toggleSound,
                    icon: Icon(
                      audio.muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                    ),
                    label: Text(audio.muted ? 'Sound: off' : 'Sound: on'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () {
                      _saveDistance();
                      Navigator.of(context).pop();
                    },
                    child: const Text('Exit to menu'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ controls

  Widget _controls(bool isCity) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (tiltOn)
            _TiltWheel(tilt: tilt, frame: frame, onTap: () => _setTilt(false))
          else ...[
            _HoldButton(
              icon: view != DriveView.side
                  ? Icons.arrow_back_rounded
                  : Icons.keyboard_arrow_up_rounded,
              label: view != DriveView.side ? 'Steer left' : 'Far lane',
              onChanged: (v) {
                input.left = v;
                if (v) input.leftTapped = true;
              },
            ),
            const SizedBox(width: 14),
            _HoldButton(
              icon: view != DriveView.side
                  ? Icons.arrow_forward_rounded
                  : Icons.keyboard_arrow_down_rounded,
              label: view != DriveView.side ? 'Steer right' : 'Near lane',
              onChanged: (v) {
                input.right = v;
                if (v) input.rightTapped = true;
              },
            ),
            const SizedBox(width: 10),
            _roundButton(
              Icons.screen_rotation_rounded,
              'Steer by tilting',
              () => _setTilt(true),
            ),
          ],
          const Spacer(),
          _HoldButton(
            icon: Icons.campaign_rounded,
            label: 'Horn',
            size: 58,
            color: const Color(0xCC5E35B1),
            onChanged: (v) {
              input.horn = v;
              if (v) input.hornTapped = true;
            },
          ),
          const Spacer(),
          _HoldButton(
            icon: Icons.remove_circle_outline,
            label: 'Brake',
            caption: 'BRAKE',
            width: 78,
            size: 96,
            color: const Color(0xCCC62828),
            onChanged: (v) => input.brake = v,
          ),
          const SizedBox(width: 14),
          _HoldButton(
            icon: Icons.speed,
            label: 'Gas',
            caption: 'GAS',
            width: 78,
            size: 124,
            color: const Color(0xCC2E7D32),
            onChanged: (v) => input.gas = v,
          ),
        ],
      ),
    );
  }
}

/// Press-and-hold control that supports multi-touch (steer + gas together).
class _HoldButton extends StatefulWidget {
  const _HoldButton({
    required this.icon,
    required this.label,
    required this.onChanged,
    this.size = 84,
    this.width,
    this.caption,
    this.color = const Color(0x99000000),
  });
  final IconData icon;
  final String label;
  final String? caption;
  final ValueChanged<bool> onChanged;
  final double size;
  final double? width;
  final Color color;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  int _pointers = 0;

  void _set(int delta) {
    final was = _pointers > 0;
    _pointers = max(0, _pointers + delta);
    final now = _pointers > 0;
    if (was != now) {
      widget.onChanged(now);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _pointers > 0;
    final w = widget.width ?? widget.size;
    return Semantics(
      button: true,
      label: widget.label,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _set(1),
        onPointerUp: (_) => _set(-1),
        onPointerCancel: (_) => _set(-1),
        child: AnimatedScale(
          scale: pressed ? 0.92 : 1,
          duration: const Duration(milliseconds: 80),
          child: Container(
            width: w,
            height: widget.size,
            decoration: BoxDecoration(
              color: pressed
                  ? Color.lerp(widget.color, Colors.white, 0.25)
                  : widget.color,
              borderRadius: BorderRadius.circular(
                widget.width != null ? 18 : widget.size / 2,
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 2,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  widget.icon,
                  color: Colors.white,
                  size: widget.width != null ? 30 : widget.size * 0.5,
                ),
                if (widget.caption != null)
                  Text(
                    widget.caption!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the current tilt as a turning steering wheel. Tap to switch back
/// to on-screen buttons.
class _TiltWheel extends StatelessWidget {
  const _TiltWheel({
    required this.tilt,
    required this.frame,
    required this.onTap,
  });
  final TiltSteering tilt;
  final ValueNotifier<int> frame;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Tilt steering on. Tap to use buttons',
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder(
              valueListenable: frame,
              builder: (_, _, _) => Transform.rotate(
                angle: tilt.value * 1.6,
                child: const CustomPaint(
                  size: Size(78, 78),
                  painter: _WheelPainter(),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'TILT · tap for buttons',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.2
      ..color = const Color(0xE6222222);
    canvas.drawCircle(c, r * 0.88, Paint()..color = const Color(0x33000000));
    canvas.drawCircle(c, r * 0.88, rim);
    final spoke = Paint()
      ..strokeWidth = r * 0.16
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xE6333333);
    canvas.drawLine(c, c.translate(-r * 0.8, 0), spoke);
    canvas.drawLine(c, c.translate(r * 0.8, 0), spoke);
    canvas.drawLine(c, c.translate(0, r * 0.8), spoke);
    canvas.drawCircle(c, r * 0.24, Paint()..color = const Color(0xFF444444));
    // Top marker so the rotation is easy to read.
    canvas.drawRect(
      Rect.fromCenter(
        center: c.translate(0, -r * 0.88),
        width: r * 0.16,
        height: r * 0.22,
      ),
      Paint()..color = const Color(0xFFFF8F00),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
