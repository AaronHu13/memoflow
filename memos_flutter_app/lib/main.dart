import 'dart:async';
import 'dart:ui' as ui;

import 'package:cryptography/cryptography.dart';
import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'app.dart';
import 'core/app_channel.dart';
import 'core/debug_ephemeral_storage.dart';
import 'core/startup_timing.dart';
import 'data/logs/log_manager.dart';

void _configureAndroidPhotoPicker() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return;
  }
  if (!isPlayAppChannel) {
    return;
  }
  final imagePickerImplementation = ImagePickerPlatform.instance;
  if (imagePickerImplementation is ImagePickerAndroid) {
    imagePickerImplementation.useAndroidPhotoPicker = true;
  }
}

void _schedulePostFirstFrameInit() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_postFirstFrameInit());
  });
}

Future<void> _postFirstFrameInit() async {
  try {
    await LogManager.instance.init();
  } catch (_) {}
  try {
    Cryptography.instance = FlutterCryptography();
  } catch (_) {}
}

void main(List<String> args) {
  StartupTiming.init();
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      _configureAndroidPhotoPicker();
      StartupTiming.bindFirstFrameTiming();
      await prepareEphemeralDebugStorage(clearExisting: true);
      StartupTiming.markStep('debug_storage_ready');

      FlutterError.onError = (details) {
        LogManager.instance.error(
          'Flutter error',
          error: details.exception,
          stackTrace: details.stack,
        );
        FlutterError.presentError(details);
      };
      ui.PlatformDispatcher.instance.onError = (error, stackTrace) {
        LogManager.instance.error(
          'Platform dispatcher error',
          error: error,
          stackTrace: stackTrace,
        );
        return false;
      };
      StartupTiming.markRunApp(target: 'main_app');
      runApp(
        const ProviderScope(
          child: App(),
        ),
      );
      _schedulePostFirstFrameInit();
    },
    (error, stackTrace) {
      LogManager.instance.error(
        'Uncaught zone error',
        error: error,
        stackTrace: stackTrace,
      );
    },
  );
}
