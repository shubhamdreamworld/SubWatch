/// The Android side (MainActivity.kt): installed streaming apps, and images
/// shared to SubWatch. Everywhere else (web, tests) it answers nothing.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class Device {
  Device._() {
    if (_android) _channel.setMethodCallHandler(_onCall);
  }

  static final Device instance = Device._();

  static const MethodChannel _channel = MethodChannel('subwatch/device');
  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final StreamController<String> _shared = StreamController<String>.broadcast();

  /// Images shared to SubWatch while it is open.
  Stream<String> get sharedImages => _shared.stream;

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method == 'sharedImage' && call.arguments is String) {
      _shared.add(call.arguments as String);
    }
  }

  /// Which of [packages] are installed. Android only shows the ones named in
  /// the manifest's `<queries>`.
  Future<Set<String>> installed(List<String> packages) async {
    if (!_android || packages.isEmpty) return {};
    try {
      final got = await _channel.invokeListMethod<String>('installedPackages', {'packages': packages});
      return {...?got};
    } catch (_) {
      return {};
    }
  }

  /// An image shared to SubWatch that opened it, once; null when none.
  Future<String?> takeSharedImage() async {
    if (!_android) return null;
    try {
      return await _channel.invokeMethod<String>('takeSharedImage');
    } catch (_) {
      return null;
    }
  }
}
