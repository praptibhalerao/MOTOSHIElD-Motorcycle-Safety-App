
import 'dart:async';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';

class CrashEvent {
  final DateTime triggeredAt;
  final double impactMagnitude;
  final bool tiltDetected;
  final bool suddenStopDetected;
  final String severity;

  CrashEvent({
    required this.triggeredAt,
    required this.impactMagnitude,
    required this.tiltDetected,
    required this.suddenStopDetected,
    required this.severity,
  });
}

class CrashDetectionService {
  static const double impactThresholdMs2 = 25.0;
  static const double tiltThresholdRadS = 4.0;
  static const double suddenStopDropKmh = 15.0;

  static const Duration correlationWindow =
      Duration(seconds: 2);

  static const Duration cooldownAfterTrigger =
      Duration(seconds: 30);

  DateTime? _lastImpactAt;
  DateTime? _lastTiltAt;
  DateTime? _lastTriggerAt;

  double _lastImpactMagnitude = 0.0;

  double? _previousSpeed;

  StreamSubscription<UserAccelerometerEvent>? _accelSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;

  void Function(CrashEvent)? onCrash;

  bool _suddenStopDetected() {
    if (_previousSpeed == null) return false;

    final speedDrop =
        _previousSpeed! - _currentSpeed;

    return speedDrop >= suddenStopDropKmh;
  }

  double _currentSpeed = 0.0;

  void updateSpeed(double speedKmh) {
    if (_previousSpeed != null) {
      final drop = _previousSpeed! - speedKmh;

      if (drop >= suddenStopDropKmh) {
        _lastSpeedDropAt = DateTime.now();
        _evaluate();
      }
    }

    _previousSpeed = speedKmh;
    _currentSpeed = speedKmh;
  }

  DateTime? _lastSpeedDropAt;

  void start({
    required void Function(CrashEvent) onCrashDetected,
  }) {
    onCrash = onCrashDetected;

    _accelSub = userAccelerometerEventStream().listen((e) {
      final magnitude = sqrt(
        e.x * e.x + e.y * e.y + e.z * e.z,
      );

      if (magnitude >= impactThresholdMs2) {
        _lastImpactAt = DateTime.now();
        _lastImpactMagnitude = magnitude;

        _evaluate();
      }
    });

    _gyroSub = gyroscopeEventStream().listen((e) {
      final rotationMagnitude = sqrt(
        e.x * e.x + e.y * e.y + e.z * e.z,
      );

      if (rotationMagnitude >= tiltThresholdRadS) {
        _lastTiltAt = DateTime.now();

        _evaluate();
      }
    });
  }

  void _evaluate() {
    final now = DateTime.now();

    if (_lastTriggerAt != null &&
        now.difference(_lastTriggerAt!) <
            cooldownAfterTrigger) {
      return;
    }

    final impactRecent = _lastImpactAt != null &&
        now.difference(_lastImpactAt!) <=
            correlationWindow;

    if (!impactRecent) return;

    final tiltRecent = _lastTiltAt != null &&
        now.difference(_lastTiltAt!) <=
            correlationWindow;

    final stopRecent = _lastSpeedDropAt != null &&
        now.difference(_lastSpeedDropAt!) <=
            correlationWindow;

    final stopped = tiltRecent || stopRecent;

    if (stopped) {
      _lastTriggerAt = now;

      final severity =
          _lastImpactMagnitude > impactThresholdMs2 * 1.6
              ? 'high'
              : 'medium';

      onCrash?.call(
        CrashEvent(
          triggeredAt: now,
          impactMagnitude: _lastImpactMagnitude,
          tiltDetected: tiltRecent,
          suddenStopDetected: stopRecent,
          severity: severity,
        ),
      );
    }
  }

  void dispose() {
    _accelSub?.cancel();
    _gyroSub?.cancel();
  }
}
