/// PK battles (a timed head-to-head between two live rooms' hosts), the connection side: the REST calls and the model. The screens stay with the live kit.
///
/// A separate entry point on purpose: the live kit 4.x exports the same names (`UTDPkBattle`...), and an app that imports both the kit and the main library of the SDK must not get an
/// `ambiguous_import`. Import this file only where the SDK's battle is wanted; a later kit re-exports it instead of defining its own.
library;

export 'src/pk/pk_api.dart';
export 'src/pk/pk_battle_model.dart';
export 'src/pk/pk_controller.dart';
export 'src/pk/pk_cross_publisher.dart';
export 'src/pk/pk_media_backend.dart';
