import 'package:flutter/foundation.dart';

/// Debug-only logging for the audio layer (never built in release, never in a customer's log).
void utdAudioLog(String Function() message) {
  if (kDebugMode) debugPrint(message());
}
