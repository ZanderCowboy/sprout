import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:sprout/core/config/app_config.dart';
import 'package:sprout/core/config/app_environment.dart';
import 'package:sprout/core/debug/debug_lens_bootstrap.dart';
import 'package:sprout/core/di/service_locator.dart';
import 'package:sprout/core/flags/remote_config_service.dart';
import 'package:sprout/core/flags/remote_feature_flag.dart';
import 'package:sprout/features/startup/startup_flow.dart';

Future<void> bootstrap({
  required String configAssetPath,
  required AppEnvironment environment,
}) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Clean path URLs for go_router on web (`/overview` instead of `/#/overview`).
  usePathUrlStrategy();

  // debug_lens is Android/iOS only — skip on web.
  if (!kIsWeb) {
    disableDebugLensAtBootstrap();
  }

  runApp(
    SproutBootstrapApp(
      configAssetPath: configAssetPath,
      environment: environment,
    ),
  );
}

/// Returns true when DebugLens should be enabled.
///
/// Enabled when development OR production with `debug_lens_enabled` flag.
/// Always false on web (`debug_lens` does not support web).
bool shouldEnableDebugLens() {
  if (kIsWeb) return false;
  final config = sl<AppConfig>();
  if (config.environment == AppEnvironment.development) {
    return true;
  }
  final remoteConfig = sl<RemoteConfigService>();
  return remoteConfig.isEnabled(RemoteFeatureFlag.debugLensEnabled);
}

/// Returns true when the Environment page entry is allowed.
///
/// Enabled when development OR production with `environment_page_enabled`.
/// Separate from [shouldEnableDebugLens] / `debug_lens_enabled`.
bool shouldEnableEnvironmentPage() {
  final config = sl<AppConfig>();
  if (config.environment == AppEnvironment.development) {
    return true;
  }
  final remoteConfig = sl<RemoteConfigService>();
  return remoteConfig.isEnabled(RemoteFeatureFlag.environmentPageEnabled);
}
