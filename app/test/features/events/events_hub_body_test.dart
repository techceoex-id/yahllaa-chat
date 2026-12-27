import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:general/src/components/web_view/web_view_routes.dart';
import 'package:general/src/core/base/slots.dart' show HomeTabBodyArgs;
import 'package:general/src/core/index.dart' show Either, Left, NetworkExceptions, NoInternetConnection, Right, ResultFuture;
import 'package:general/src/core/theme/app_theme_mode.dart';
import 'package:general/src/core/ui/ui.dart';
import 'package:general/src/features/events/data/event_hub_item.dart';
import 'package:general/src/features/events/data/events_hub_repository.dart';
import 'package:general/src/features/events/events_assets.dart';
import 'package:general/src/features/events/presentation/events_hub.dart';
import 'package:general/src/features/events/presentation/events_hub_body.dart';

import 'events_texts.dart';

/// The events tab as the person sees it: the loading shape, the groups, the empty and failed panels, the tap that opens the page.
class _Repo implements EventsHubRepository {
  _Repo(this.next);
  Future<Either<NetworkExceptions, List<EventHubItem>>> Function() next;
  int calls = 0;

  @override
  ResultFuture<List<EventHubItem>> fetch() {
    calls++;
    return next();
  }
}

final _now = DateTime.utc(2026, 11, 11, 12);

EventHubItem _item(String type, String state, Duration from, Duration to, {String url = ''}) => EventHubItem(
      type: type,
      title: 'Title $type',
      subtitle: 'Sentence $type',
      state: switch (state) {
        'live' => EventHubState.live,
        'upcoming' => EventHubState.upcoming,
        _ => EventHubState.ended,
      },
      startsAt: _now.add(from),
      endsAt: _now.add(to),
      url: url,
      order: 0,
    );

final _three = [
  _item('weekly_cp', 'ended', const Duration(days: -9), const Duration(days: -2), url: 'https://other.example/cp'),
  _item('weekly_star', 'live', const Duration(days: -1), const Duration(days: 6), url: 'https://other.example/star'),
  _item('charge_event', 'upcoming', const Duration(days: 2), const Duration(days: 9)),
];

void main() {
  setUp(loadEventsEnglish);

  Future<void> pump(WidgetTester tester, EventsHub hub, {List<String>? pushed, TextDirection direction = TextDirection.ltr}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(
        onGenerateRoute: (s) {
          if (s.name == WebViewRoutes.page) pushed?.add((s.arguments as Map)['url'] as String);
          return MaterialPageRoute(settings: s, builder: (_) => const SizedBox());
        },
        home: Scaffold(
          body: Directionality(textDirection: direction, child: EventsHubBody(args: const HomeTabBodyArgs(horizontalPadding: 16), hub: hub, now: () => _now)),
        ),
      ),
    ));
  }

  testWidgets('while it loads: four card-shaped skeletons and no word', (tester) async {
    final gate = Completer<Either<NetworkExceptions, List<EventHubItem>>>();
    await pump(tester, EventsHub(_Repo(() => gate.future)));
    await tester.pump();
    expect(find.byType(AppEventCardSkeleton), findsNWidgets(4));
    expect(find.byType(AppEventCard), findsNothing);
  });

  testWidgets('the cards come in three groups: live, upcoming, ended', (tester) async {
    await pump(tester, EventsHub(_Repo(() async => Right(_three))));
    await tester.pumpAndSettle();
    expect(find.byType(AppEventCard), findsNWidgets(3));
    double y(String t) => tester.getTopLeft(find.text(t).first).dy;
    expect(y('Live now'), lessThan(y('Title weekly_star')));
    expect(y('Title weekly_star'), lessThan(y('Coming soon')));
    expect(y('Coming soon'), lessThan(y('Title charge_event')));
    expect(y('Title charge_event'), lessThan(y('Recently ended')));
    expect(y('Recently ended'), lessThan(y('Title weekly_cp')));
  });

  testWidgets('a card says its state and its countdown', (tester) async {
    await pump(tester, EventsHub(_Repo(() async => Right(_three))));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppChip, 'Live now'), findsOneWidget);
    expect(find.widgetWithText(AppChip, 'Upcoming'), findsOneWidget);
    expect(find.widgetWithText(AppChip, 'Ended'), findsOneWidget);
    expect(find.text('Ends in 6 days'), findsOneWidget);
    expect(find.text('Starts in 2 days'), findsOneWidget);
    expect(find.text('Ended 2 days ago'), findsOneWidget);
  });

  testWidgets('each kind has its own picture and an unknown kind the generic one', (tester) async {
    expect(eventArtFor('weekly_star'), EventsAssets.ranking);
    expect(eventArtFor('charge_event'), EventsAssets.rewards);
    expect(eventArtFor('weekly_cp'), EventsAssets.cp);
    expect(eventArtFor('pk'), EventsAssets.pk);
    expect(eventArtFor('pk_event'), EventsAssets.pk);
    expect(eventArtFor('a_kind_nobody_drew'), EventsAssets.events);
  });

  testWidgets('a tap opens the event page of that card', (tester) async {
    final pushed = <String>[];
    await pump(tester, EventsHub(_Repo(() async => Right(_three))), pushed: pushed);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title weekly_star'));
    await tester.pumpAndSettle();
    expect(pushed, ['https://other.example/star']);
  });

  testWidgets('nothing to show: the empty panel with its words, no button', (tester) async {
    await pump(tester, EventsHub(_Repo(() async => const Right(<EventHubItem>[]))));
    await tester.pumpAndSettle();
    expect(find.text('No events at the moment'), findsOneWidget);
    expect(find.text('Events will appear here when they start.'), findsOneWidget);
    expect(find.byType(AppEventCard), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('a failed load: the failed panel; its retry loads the cards', (tester) async {
    var ok = false;
    final repo = _Repo(() async => ok ? Right(_three) : const Left(NetworkExceptions()));
    await pump(tester, EventsHub(repo));
    await tester.pumpAndSettle();
    expect(find.byType(AppErrorView), findsOneWidget);
    expect(find.byType(AppEventCard), findsNothing);
    ok = true;
    await tester.tap(find.byType(AppErrorView).evaluate().isEmpty ? find.byType(Scaffold) : find.descendant(of: find.byType(AppErrorView), matching: find.byType(InkWell)).last);
    await tester.pumpAndSettle();
    expect(repo.calls, 2);
    expect(find.byType(AppEventCard), findsNWidgets(3));
  });

  for (final dark in [false, true]) {
    testWidgets('every state is drawn from right to left too, ${dark ? 'dark' : 'light'}', (tester) async {
      AppThemeMode.setForTest(dark ? ThemeChoice.dark : ThemeChoice.light);
      addTearDown(() => AppThemeMode.setForTest(null));
      final answers = <Type, Either<NetworkExceptions, List<EventHubItem>>>{
        AppEventCard: Right(_three),
        AppEmptyState: const Right(<EventHubItem>[]),
        AppErrorView: const Left(NetworkExceptions()),
      };
      for (final answer in answers.entries) {
        await tester.pumpWidget(const SizedBox());
        await pump(tester, EventsHub(_Repo(() async => answer.value)), direction: TextDirection.rtl);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(answer.key), findsWidgets);
        expect(Directionality.of(tester.element(find.byType(answer.key).first)), TextDirection.rtl);
      }
    });
  }

  testWidgets('offline has its own panel', (tester) async {
    await pump(tester, EventsHub(_Repo(() async => const Left(NoInternetConnection()))));
    await tester.pumpAndSettle();
    expect(tester.widget<AppErrorView>(find.byType(AppErrorView)).offline, isTrue);
  });

  testWidgets('an event that ends while the screen is open moves to the ended group without a reload', (tester) async {
    var now = _now;
    final hub = EventsHub(_Repo(() async => Right([_item('weekly_star', 'live', const Duration(days: -1), const Duration(minutes: 5))])));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(
        home: Scaffold(body: EventsHubBody(args: const HomeTabBodyArgs(horizontalPadding: 16), hub: hub, now: () => now)),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Live now'), findsNWidgets(2), reason: 'the group title and the chip');
    now = _now.add(const Duration(minutes: 6));
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Live now'), findsNothing);
    expect(find.text('Recently ended'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
