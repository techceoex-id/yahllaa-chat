/// Headless UTD Stream SDK — UTD-media-based audio/video for Flutter with no UI.
///
/// Exposes the four product types as logic-only sessions:
///   - [UTDCallSession]        — 1:1 audio_call / video_call
///   - [UTDLiveStreamSession]  — one host + unlimited viewers + uncapped co-hosts
///   - [UTDAudioRoomSession]   — seat-based speakers + listeners
///
/// Entry point: [UTDStreamClient]. Render any UI you like from the sessions' `ValueListenable`s and
/// the raw the media engine event stream.
library;

export 'src/utd_stream_client.dart';
export 'src/models.dart';
export 'src/api/utd_api_client.dart' show utdStreamExceptionFromDio;
export 'src/core/chat_limits.dart';
export 'src/core/seat_revision.dart';
export 'src/core/token_expiry.dart';
export 'src/core/token_source.dart';
export 'src/core/sdk_version.dart';
export 'src/quality/path_facts.dart';
export 'src/core/data_frame.dart';
export 'src/core/connection_state.dart';
export 'src/core/server_owned_attributes.dart' show utdServerOwnedAttributesMessage, utdIsServerOwnedAttributesRefusal;
export 'src/core/reconnect_schedule.dart';
export 'src/core/rejoin_coordinator.dart'
    show UTDRejoinCoordinator, UTDRejoinOutcome, UTDRejoinProgress, UTDRecoveryTakeover, UTDTakeoverReason, utdIsTerminalRejoinError, utdIsTransientMintError;
export 'src/core/token_renewal.dart';
export 'src/quality/quality_api.dart';
export 'src/quality/quality_reporter.dart' show UTDQualityConfig, UTDQualityEnvironment, UTDQualityReporter;
export 'src/core/data_router.dart';
export 'src/core/device_id.dart';
export 'src/audio/audio_mode.dart' show UTDAudioMode, UTDAudioProfile;
export 'src/foreground/foreground_service.dart';
export 'src/audio/device_audio_profile.dart';
export 'src/commands/command_transport.dart';
export 'src/commands/room_command.dart';
export 'src/commands/room_commands.dart' show UTDRoomCommands, kUTDRoomCommandType;
export 'src/audio/device_identity.dart' show UTDDeviceIdentity, boundDeviceString;
export 'src/core/redial_pacer.dart';
export 'src/core/connect_budget.dart';
export 'src/core/device_info.dart';
export 'src/core/utd_room.dart';
export 'src/video/video_options.dart';
export 'src/moderation/utd_moderation.dart';
export 'src/room_ops/room_ops.dart';
export 'src/seats/seat_actions.dart' show UTDSeatActions, UTDSeatPolicy, UTDSeatTransport;
export 'src/signal/utd_signal_client.dart';
export 'src/session/utd_event_handler.dart';
export 'src/session/utd_session.dart';
export 'src/session/utd_call_session.dart';
export 'src/session/utd_live_stream_session.dart';
export 'src/session/utd_audio_room_session.dart';
export 'src/session/room_state.dart';
export 'src/session/join_flow.dart';

// Re-export the media engine participant/track types host apps need to render media, so they don't have
// to add a direct utd_media_client import just to read what the sessions expose.
export 'package:utd_media_client/utd_media_client.dart'
    show
        Room,
        RoomEvent,
        Participant,
        LocalParticipant,
        RemoteParticipant,
        TrackPublication,
        RemoteTrackPublication,
        VideoTrack,
        AudioTrack;
