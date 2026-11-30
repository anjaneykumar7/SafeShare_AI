import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Something another app shared to ShareLess through the Android share sheet.
/// Exactly one of [bytes], [text] or [error] is set.
class SharedItem {
  const SharedItem({this.name, this.bytes, this.text, this.error});

  factory SharedItem.fromMap(Map<Object?, Object?> map) => SharedItem(
        name: map['name'] as String?,
        bytes: map['bytes'] as Uint8List?,
        text: map['text'] as String?,
        error: map['error'] as String?,
      );

  /// File name from the sending app, or the subject of shared text.
  final String? name;
  final Uint8List? bytes;
  final String? text;
  final String? error;
}

/// Receives shares from other apps (Android only). The native side keeps the
/// latest share until [take] is called and bumps [arrivals] when a new one
/// comes in while the app is open. Shared content stays in memory.
class ShareIntake {
  ShareIntake({MethodChannel channel = const MethodChannel('shareless/share_intent'), bool? supported})
      : _channel = channel,
        supported = supported ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final MethodChannel _channel;
  final bool supported;

  /// Increments each time a share arrives while the app is running.
  final ValueNotifier<int> arrivals = ValueNotifier(0);

  bool _listening = false;

  /// Starts listening for shares that arrive while the app is open.
  void listen() {
    if (!supported || _listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shareAvailable') arrivals.value++;
      return null;
    });
  }

  /// The pending share, if any. Each share is returned once.
  Future<SharedItem?> take() async {
    if (!supported) return null;
    try {
      final map = await _channel.invokeMethod<Map<Object?, Object?>>('takePending');
      return map == null ? null : SharedItem.fromMap(map);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return SharedItem(error: 'Could not open what was shared (${e.code}).');
    }
  }
}
