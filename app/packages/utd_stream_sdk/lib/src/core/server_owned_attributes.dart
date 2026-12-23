import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show visibleForTesting;

/// What the developer is told when a device's own attribute write is refused because the project is server-owned.
const String utdServerOwnedAttributesMessage =
    'Participant attributes (avatar, frame, badges, name) were refused: this project has '
    'participant_attrs_server_owned=true (the default for new projects), so a device cannot write its own. '
    'Send `attributes` from your backend when it mints the token (POST /api/v1/token with X-App-Secret); '
    'the engine puts them on the participant for everyone. Nothing is wrong with the network or the app: '
    'see "participant display attributes" in the integration guide. This message is shown once per session.';

/// Whether [error] is the media server refusing a participant's write to its OWN attributes, metadata or name
/// (the token carries no `canUpdateOwnMetadata`; the media client reports `Signal request failed: ... NOT_ALLOWED`).
bool utdIsServerOwnedAttributesRefusal(Object error) {
  final text = error.toString();
  return text.contains('NOT_ALLOWED') || (text.contains('Signal request failed') && text.toLowerCase().contains('permission'));
}

/// An integration mistake the developer must see, in release builds too (level SEVERE). Rare by construction: it
/// fires on a wrong CALL, never on a flaky network.
void utdIntegrationError(String message, {String name = 'UTDStream'}) {
  final sink = utdIntegrationErrorSink;
  if (sink != null) sink(message);
  developer.log(message, name: name, level: 1000);
}

/// Test seam: sees every [utdIntegrationError] message.
@visibleForTesting
void Function(String message)? utdIntegrationErrorSink;
