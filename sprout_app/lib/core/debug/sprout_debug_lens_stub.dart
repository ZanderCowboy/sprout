import 'package:flutter/widgets.dart';

/// Web stub for Debug Lens (package is Android/iOS only).
class SproutDebugLens {
  SproutDebugLens._();

  static final NavigatorObserver navigatorObserver = NavigatorObserver();

  static Widget wrap(Widget child) => child;

  static bool get isBubbleVisible => false;

  static Future<void> setBubbleVisible(bool visible) async {}

  static void show(BuildContext context) {}

  static void enable() {}

  static Future<void> setRemoteConfigData(
    Map<String, Object?> data, {
    String? sourceLabel,
  }) async {}
}
