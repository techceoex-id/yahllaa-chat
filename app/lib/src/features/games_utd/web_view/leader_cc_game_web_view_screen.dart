import 'package:general/src/features/games/games.dart';
import 'package:general/src/features/games_utd/web_view/game_loading_screen.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// The provider's game in a web view, filling the space it is given. The controller is made once, so the game keeps
/// its state while the sheet around it is rebuilt or resized.
class LeaderCCGameWebViewScreen extends StatefulWidget {
  final String gameUrl;

  const LeaderCCGameWebViewScreen({
    super.key,
    required this.gameUrl,
  });

  @override
  State<LeaderCCGameWebViewScreen> createState() =>
      _LeaderCCGameWebViewScreenState();
}

class _LeaderCCGameWebViewScreenState extends State<LeaderCCGameWebViewScreen> {
  late final WebViewController _controller;
  final ValueNotifier<bool> _isLoading = ValueNotifier(true);

  @override
  void initState() {
    super.initState();
    _initializeWebViewController();
  }

  @override
  void dispose() {
    _isLoading.dispose();
    di<ExploreBloc>().add(const StopGameEvent());

    // The web cache is kept on purpose: the provider serves a game's files as immutable and changes the url for a new
    // version, so the second opening loads from the device. Clearing it would also empty the cache of every other web
    // view of the app.
    if (!ActiveSessions.any) WakelockPlus.disable();
    super.dispose();
  }

  void _initializeWebViewController() {
    try {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(ColorManager.transparent)
        ..addJavaScriptChannel(
          'pay',
          onMessageReceived: (message) {
            Methods.printLog('💰 pay callback: ${message.message}');
          },
        )
        ..addJavaScriptChannel(
          'closeGame',
          onMessageReceived: (message) {
            Methods.printLog('🕹️ closeGame callback');
            if (mounted) Navigator.pop(context);
          },
        )
        ..addJavaScriptChannel(
          'loadComplete',
          onMessageReceived: (message) {
            Methods.printLog('✅ game load complete');
            _isLoading.value = false;
          },
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (url) async {
              await _controller.runJavaScript("""
        console.log = function(){};
        console.error = function(){};
        console.warn = function(){};
      """);
              Methods.printLog('🌍 Page finished: $url');
              _isLoading.value = false;
            },
            onWebResourceError: (error) {
              Methods.printLog('🚨 page error: ${error.description}');
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.gameUrl));
      WakelockPlus.enable();
    } catch (e, s) {
      Methods.printLog('❌ _initializeWebViewController error: $e\n$s');
    }
  }

  void updateCoin() {
    try {
      _controller.runJavaScript('updateCoin();');
      Methods.printLog('💰 updateCoin called');
    } catch (e, s) {
      Methods.printLog('❌ updateCoin error: $e\n$s');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      showAppBar: false,
      backgroundColor: ColorManager.transparent,
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),

          ValueListenableBuilder<bool>(
            valueListenable: _isLoading,
            builder: (_, value, __) {
              return value
                  ? const GameLoadingScreen()
                  : const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }
}
