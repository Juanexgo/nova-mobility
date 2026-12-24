import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Data shown by the iOS Live Activity. Never includes the passenger PIN,
/// identity or precise location.
class LiveActivityProgress {
  const LiveActivityProgress({
    required this.status,
    required this.instruction,
    required this.remainingKilometers,
    required this.remainingMinutes,
    required this.driverName,
  });
  final String status, instruction, driverName;
  final double remainingKilometers;
  final int remainingMinutes;

  Map<String, Object?> toMap() => {
    'status': status,
    'instruction': instruction,
    'remainingKilometers': remainingKilometers,
    'remainingMinutes': remainingMinutes,
    'driverName': driverName,
  };
}

/// Bridge to the native ActivityKit implementation in `AppDelegate.swift`.
/// It is a no-op outside iOS, so web and Android builds stay unaffected.
class LiveActivityService {
  LiveActivityService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('nova.live_activity');
  final MethodChannel _channel;

  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<String?> start({
    required String tripID,
    required String origin,
    required String destination,
    required LiveActivityProgress progress,
  }) async {
    if (!supported) return null;
    return _channel.invokeMethod<String>('start', {
      ...progress.toMap(),
      'tripID': tripID,
      'origin': origin,
      'destination': destination,
    });
  }

  Future<bool> update({
    required String tripID,
    required LiveActivityProgress progress,
  }) async {
    if (!supported) return false;
    return await _channel.invokeMethod<bool>('update', {
      ...progress.toMap(),
      'tripID': tripID,
    }) ??
        false;
  }

  Future<bool> end(String tripID) async {
    if (!supported) return false;
    return await _channel.invokeMethod<bool>('end', {'tripID': tripID}) ?? false;
  }
}
