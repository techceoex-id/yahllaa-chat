import 'package:general/src/core/base/places.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/games/presentation/open_game/open_game_bloc.dart';
import 'package:general/src/features/games/presentation/open_game/open_game_event.dart';
import 'package:general/src/features/games_utd/web_view/leader_cc_game_web_view_screen.dart';
import 'package:general/src/features/games_utd/web_view/mini_game_sheet.dart';

/// The place other features open a game from: the `games.launch` action. A caller passes `context` (a BuildContext), `url`
/// (the catalog's), and optionally `gameId` (int, the server counts the play) and `mini` (bool: the game plays in the mini sheet over
/// the caller's screen instead of a page). Nobody fills it without UTD Games: the game entries are not drawn.
const String gamesLaunchPlace = 'games.launch';

/// One game to open: the catalog id (the server counts the play) and the game's url as the catalog sent it. The launcher adds
/// the user, token and language itself.
class GameLaunch {
  const GameLaunch({
    required this.url,
    this.gameId,
    this.mini = false,
  });

  final String url;
  final int? gameId;

  /// Plays in the mini sheet over the screen that opened it (that screen stays in sight and keeps going); false is a page of its own.
  final bool mini;
}

/// The games feature's launcher: counts the play, builds the game url with the user, token and language, and shows the
/// web view: a full page, or the mini sheet over the screen that opened it.
class GamesLauncher {
  const GamesLauncher();

  /// How many games are open right now (a page or the mini sheet). Other features read it to keep their effects off the game.
  static final ValueNotifier<int> openGames = ValueNotifier<int>(0);

  /// What the games page and the other screens call, by the `games.launch` key.
  static final PlaceEntry entry = PlaceEntry(id: 'games_utd', data: {
    // true while a game plays (page or mini sheet): effects of other features keep off the game
    'gameOpen': () => openGames.value > 0,
    'gameTicker': () => openGames,
    'call': (Map<String, Object?> args) async {
      final context = args['context'];
      if (context is BuildContext) {
        await const GamesLauncher().launch(
          context,
          GameLaunch(
            url: '${args['url'] ?? ''}',
            gameId: args['gameId'] as int?,
            mini: args['mini'] == true,
          ),
        );
      }
      return <String, Object?>{};
    },
  });

  static const _langMap = {
    'en': 'en-US',
    'ar': 'ar-SA',
    'tr': 'tr-TR',
    'hi': 'hi-IN',
    'ur': 'ur-PK',
  };

  /// The url the web view loads for [gameUrl] (the catalog's url).
  static String buildUrl(String gameUrl) {
    final uid = '${MyDataModel.getInstance().id}';
    final token = Methods.getUserToken();
    final langCode = _langMap[Methods.getLang()] ?? 'en-US';
    // The params go before a #fragment, and after a ? only when the catalog url already has a query; a url without one gets the ?.
    final hash = gameUrl.indexOf('#');
    final base = hash < 0 ? gameUrl : gameUrl.substring(0, hash);
    final fragment = hash < 0 ? '' : gameUrl.substring(hash);
    final sep = base.endsWith('?') || base.endsWith('&') ? '' : (base.contains('?') ? '&' : '?');
    return '$base${sep}uid=$uid&token=$token&lang=$langCode$fragment';
  }

  Future<void> launch(BuildContext context, GameLaunch game) async {
    final id = game.gameId;
    if (id != null) di<OpenGameBloc>().add(OpenGameEvent(id: id));

    // Launch on whether the game HAS a url, not on a type number.
    if (game.url.isEmpty) return;
    final view = LeaderCCGameWebViewScreen(gameUrl: buildUrl(game.url));

    openGames.value++;
    try {
      await _show(context, game, view);
    } finally {
      if (openGames.value > 0) openGames.value--;
    }
  }

  Future<void> _show(BuildContext context, GameLaunch game, Widget view) async {
    if (!game.mini) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => view),
      );
      return;
    }
    if (!context.mounted) return;
    // Not opaque and with a clear barrier: the screen under the sheet is still drawn and keeps going (its sound, its chat, everyone on it).
    // Touching that screen while a game plays does nothing: the barrier takes the touch and keeps the game (Salim 2026-11-23, until the
    // owner says otherwise). A drag in the game is the game's. Only the game's own back button (closeGame) and the back key end it.
    await showAppBottomSheet<void>(
      context,
      bare: true,
      dismissible: false,
      barrierColor: ColorManager.transparent,
      child: MiniGameSheet(child: view),
    );
  }
}
