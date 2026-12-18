import 'package:flutter/foundation.dart';

import 'package:sprout/core/debug/debug_lens_bootstrap_stub.dart'
    if (dart.library.io) 'package:sprout/core/debug/debug_lens_bootstrap_io.dart'
    as impl;

/// Disables Debug Lens at process start (before [runApp]).
///
/// No-op on web — `debug_lens` is Android/iOS only.
void disableDebugLensAtBootstrap() {
  if (kIsWeb) return;
  impl.disableDebugLensAtBootstrap();
}
