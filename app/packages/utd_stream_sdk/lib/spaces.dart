/// UTD Spaces: shared worlds with people moving in them and talking by distance. The wire protocol of the city shard byte for byte (the engine calls it `city`), the client,
/// the interpolation of the entities around the user, the map (`map.v1`) and the rules of the voice.
///
/// Import it next to the SDK: `import 'package:utd_stream_sdk/spaces.dart';`. The media side of the voice (a [CityVoiceDriver] over the media client) is
/// `package:utd_stream_sdk/spaces_voice.dart`.
library;

export 'src/spaces/client.dart';
export 'src/spaces/direction.dart';
export 'src/spaces/join.dart';
export 'src/spaces/map.dart';
export 'src/spaces/sprites.dart';
export 'src/spaces/transport.dart';
export 'src/spaces/url_policy.dart';
export 'src/spaces/room_name.dart';
export 'src/spaces/voice.dart';
export 'src/spaces/wire.dart';
export 'src/spaces/world.dart';
