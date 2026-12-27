import 'package:flutter_test/flutter_test.dart';
import 'package:general/src/components/web_view/web_view_bridge.dart';
import 'package:general/src/components/web_view/web_view_events.dart';
import 'package:general/src/core/index.dart' hide ProgressCallback;
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// The page host driven through a fake `WebViewPlatform`: the page is shown at 60%, a failed main frame offers a retry that loads again,
/// `close_page` closes the page, and the phone back goes back inside the page or closes it.
class _Nav extends PlatformNavigationDelegate {
  _Nav(super.params) : super.implementation();
  PageEventCallback? started, finished;
  ProgressCallback? progress;
  WebResourceErrorCallback? error;
  NavigationRequestCallback? request;

  @override
  Future<void> setOnPageStarted(PageEventCallback c) async => started = c;
  @override
  Future<void> setOnPageFinished(PageEventCallback c) async => finished = c;
  @override
  Future<void> setOnProgress(ProgressCallback c) async => progress = c;
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback c) async => error = c;
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback c) async => request = c;
  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback c) async {}
  @override
  Future<void> setOnUrlChange(UrlChangeCallback c) async {}
  @override
  Future<void> setOnHttpAuthRequest(HttpAuthRequestCallback c) async {}
  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback c) async {}
}

class _Ctl extends PlatformWebViewController {
  _Ctl(super.params) : super.implementation();
  _Nav? nav;
  final loads = <Uri>[];
  final scripts = <String>[];
  final channels = <String, void Function(JavaScriptMessage)>{};
  String? page;
  bool canBack = false;
  int backs = 0;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode m) async {}
  @override
  Future<void> setBackgroundColor(Color c) async {}
  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams p) async => channels[p.name] = p.onMessageReceived;
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate d) async => nav = d as _Nav;
  @override
  Future<void> loadRequest(LoadRequestParams p) async => loads.add(p.uri);
  @override
  Future<void> runJavaScript(String js) async => scripts.add(js);
  @override
  Future<Object> runJavaScriptReturningResult(String js) async => '';
  @override
  Future<String?> currentUrl() async => page;
  @override
  Future<bool> canGoBack() async => canBack;
  @override
  Future<void> goBack() async => backs++;
}

class _Platform extends WebViewPlatform {
  _Ctl? ctl;
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams p) => _Nav(p);
  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams p) => ctl = _Ctl(p);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams p) => _Widget(p);
}

class _Widget extends PlatformWebViewWidget {
  _Widget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand(key: ValueKey('fake_web_view'));
}

void main() {
  const host = 'trusted.example.org';
  const url = 'https://$host/weekly-star-view';
  late _Platform platform;

  setUp(() {
    platform = _Platform();
    WebViewPlatform.instance = platform;
    WebViewBridge.trustHost(host);
  });
  tearDown(() {
    WebViewBridge.clearCommands();
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(ScreenUtilInit(
      designSize: const Size(375, 812),
      builder: (_, __) => MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            key: const ValueKey('opener'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WebViewEvents(url: url))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('opener')));
    await _settle(tester);
  }

  bool opened() => find.byType(WebViewEvents).evaluate().isNotEmpty;
  String nonceOf(_Ctl c) => RegExp(r"const nonce = '([0-9a-f]+)'").firstMatch(c.scripts.firstWhere((s) => s.contains('const nonce')))!.group(1)!;

  testWidgets('the page loads the url once and shows the loader until progress 60', (tester) async {
    await open(tester);
    final c = platform.ctl!;
    expect(c.loads.length, 1);
    expect(c.loads.single.toString(), url);
    expect(find.byType(AppLoading), findsOneWidget);

    c.nav!.progress!(59);
    await tester.pump();
    expect(find.byType(AppLoading), findsOneWidget);

    c.nav!.progress!(60);
    await tester.pump();
    expect(find.byType(AppLoading), findsNothing);
  });

  testWidgets('the page finishing shows it even when no progress came', (tester) async {
    await open(tester);
    final c = platform.ctl!;
    c.nav!.finished!(url);
    await tester.pump();
    expect(find.byType(AppLoading), findsNothing);
  });

  testWidgets('a failed main frame shows a retry that loads the page again; a failed sub-resource does not', (tester) async {
    await open(tester);
    final c = platform.ctl!;
    c.nav!.error!(const WebResourceError(errorCode: -2, description: 'x', isForMainFrame: false));
    await tester.pump();
    expect(find.byType(AppButton), findsNothing);

    c.nav!.error!(const WebResourceError(errorCode: -2, description: 'x', isForMainFrame: true));
    await tester.pump();
    expect(find.byType(AppButton), findsOneWidget);
    expect(c.loads.length, 1);

    await tester.tap(find.byType(AppButton));
    await tester.pump();
    expect(c.loads.length, 2);
    expect(c.loads.last.toString(), url);
    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('close_page from the trusted page with the nonce closes the page', (tester) async {
    await open(tester);
    final c = platform.ctl!..page = url;
    c.nav!.finished!(url);
    await tester.pump();
    c.channels['AppChannel']!(JavaScriptMessage(message: '${nonceOf(c)}|close_page'));
    await _settle(tester);
    expect(opened(), isFalse);
  });

  testWidgets('close_page with a wrong nonce, or from a page that is not trusted, does nothing', (tester) async {
    await open(tester);
    final c = platform.ctl!..page = url;
    c.nav!.finished!(url);
    await tester.pump();
    c.channels['AppChannel']!(const JavaScriptMessage(message: 'bad|close_page'));
    await _settle(tester);
    expect(opened(), isTrue);

    c.page = 'https://evil.example.org/p';
    c.channels['AppChannel']!(JavaScriptMessage(message: '${nonceOf(c)}|close_page'));
    await _settle(tester);
    expect(opened(), isTrue);
  });

  testWidgets('the phone back goes back inside the page when it has history', (tester) async {
    await open(tester);
    final c = platform.ctl!..canBack = true;
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(c.backs, 1);
    expect(opened(), isTrue);
  });

  testWidgets('the phone back closes the page when it has no history', (tester) async {
    await open(tester);
    final c = platform.ctl!..canBack = false;
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(c.backs, 0);
    expect(opened(), isFalse);
  });

  testWidgets('a new page start puts the loader back and drops the old nonce', (tester) async {
    await open(tester);
    final c = platform.ctl!..page = url;
    c.nav!.finished!(url);
    await tester.pump();
    final old = nonceOf(c);
    c.nav!.started!(url);
    await tester.pump();
    expect(find.byType(AppLoading), findsOneWidget);
    c.channels['AppChannel']!(JavaScriptMessage(message: '$old|close_page'));
    await _settle(tester);
    expect(opened(), isTrue);
  });
}

/// Not pumpAndSettle: the loader and the progress bar animate for as long as the page is loading.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}
