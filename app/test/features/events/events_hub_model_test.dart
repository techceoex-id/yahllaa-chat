import 'package:easy_localization/src/localization.dart';
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:general/src/core/index.dart' show Left, NetworkExceptions, RequestState, ResultFuture, Right, Either;
import 'package:general/src/features/events/data/event_hub_item.dart';
import 'package:general/src/features/events/data/events_hub_repository.dart';
import 'package:general/src/features/events/events_strings.dart';
import 'package:general/src/features/events/presentation/event_countdown.dart';
import 'package:general/src/features/events/presentation/events_hub.dart';

import 'events_texts.dart';

Map<String, Object?> card(String type, String state, DateTime from, DateTime to, {int order = 0, String title = 'T'}) => {
      'type': type,
      'title': '$title $type',
      'subtitle': 'S',
      'state': state,
      'starts_at': from.toIso8601String(),
      'ends_at': to.toIso8601String(),
      'url': '/$type-view',
      'order': order,
    };

class _Repo implements EventsHubRepository {
  _Repo(this.answers);
  final List<Either<NetworkExceptions, List<EventHubItem>>> answers;
  int calls = 0;

  @override
  ResultFuture<List<EventHubItem>> fetch() async => answers[calls++ < answers.length ? calls - 1 : answers.length - 1];
}

void main() {
  final now = DateTime.utc(2026, 11, 11, 12);
  EventHubItem item(String type, String state, Duration from, Duration to, {int order = 0}) =>
      EventHubItem.tryParse(card(type, state, now.add(from), now.add(to), order: order))!;

  group('reading a card', () {
    test('every key the server sends is read', () {
      final e = EventHubItem.tryParse(card('weekly_star', 'live', now, now.add(const Duration(days: 7)), order: 10))!;
      expect([e.type, e.title, e.subtitle, e.state, e.url, e.order], ['weekly_star', 'T weekly_star', 'S', EventHubState.live, '/weekly_star-view', 10]);
      expect(e.endsAt, now.add(const Duration(days: 7)));
    });

    test('a card with no type, title, readable date or known state is left out', () {
      final ok = card('weekly_cp', 'live', now, now);
      expect(EventHubItem.tryParse(ok), isNotNull);
      expect(EventHubItem.tryParse({...ok, 'type': ''}), isNull);
      expect(EventHubItem.tryParse({...ok, 'title': ''}), isNull);
      expect(EventHubItem.tryParse({...ok, 'ends_at': 'soon'}), isNull);
      expect(EventHubItem.tryParse({...ok, 'state': 'paused'}), isNull);
      expect(EventHubItem.tryParse('nope'), isNull);
    });
  });

  group('the state moves forward with the clock and never back', () {
    test('live ends when its end passes', () {
      final e = item('a', 'live', const Duration(days: -1), const Duration(minutes: 5));
      expect(e.stateAt(now), EventHubState.live);
      expect(e.stateAt(now.add(const Duration(minutes: 5))), EventHubState.ended);
    });

    test('upcoming goes live at its start', () {
      final e = item('a', 'upcoming', const Duration(hours: 1), const Duration(days: 2));
      expect(e.stateAt(now), EventHubState.upcoming);
      expect(e.stateAt(now.add(const Duration(hours: 1))), EventHubState.live);
    });

    test('ended stays ended even when the dates say otherwise', () {
      expect(item('a', 'ended', const Duration(days: -3), const Duration(days: 3)).stateAt(now), EventHubState.ended);
    });
  });

  test('the groups: live ends soonest first, upcoming starts soonest first, ended ended last first; a tie keeps the features order', () {
    final g = groupEvents([
      item('live_late', 'live', const Duration(days: -1), const Duration(days: 5)),
      item('live_soon', 'live', const Duration(days: -1), const Duration(days: 1)),
      item('up_far', 'upcoming', const Duration(days: 4), const Duration(days: 9)),
      item('up_near', 'upcoming', const Duration(days: 2), const Duration(days: 9)),
      item('end_old', 'ended', const Duration(days: -9), const Duration(days: -6)),
      item('end_new', 'ended', const Duration(days: -9), const Duration(days: -1)),
      item('tie_b', 'live', const Duration(days: -1), const Duration(days: 3), order: 20),
      item('tie_a', 'live', const Duration(days: -1), const Duration(days: 3), order: 10),
    ], now);
    expect(g[EventHubState.live]!.map((e) => e.type), ['live_soon', 'tie_a', 'tie_b', 'live_late']);
    expect(g[EventHubState.upcoming]!.map((e) => e.type), ['up_near', 'up_far']);
    expect(g[EventHubState.ended]!.map((e) => e.type), ['end_new', 'end_old']);
  });

  group('the countdown line', () {
    setUp(() => loadEventsEnglish());

    String line(String state, Duration to, {Duration from = const Duration(days: -30)}) {
      final e = item('a', state, from, to);
      return eventCountdown(e, e.stateAt(now), now, locale: 'en');
    }

    test('two units at most', () {
      expect(line('live', const Duration(days: 6, hours: 19, minutes: 40)), 'Ends in 6 days 19 hours');
      expect(line('live', const Duration(hours: 4, minutes: 12)), 'Ends in 4 hours 12 minutes');
      expect(line('live', const Duration(minutes: 37)), 'Ends in 37 minutes');
    });

    test('a unit that is zero is not said, and one is singular', () {
      expect(line('live', const Duration(days: 1)), 'Ends in 1 day');
      expect(line('live', const Duration(days: 3)), 'Ends in 3 days');
      expect(line('live', const Duration(seconds: 20)), 'Ends in less than a minute');
    });

    test('upcoming counts to the start, ended counts since the end', () {
      expect(line('upcoming', const Duration(days: 9), from: const Duration(days: 3)), 'Starts in 3 days');
      expect(line('ended', const Duration(days: -5), from: const Duration(days: -12)), 'Ended 5 days ago');
    });

    test('Arabic picks its own shape: one, two, 3 to 10, the rest', () {
      Localization.load(const Locale('ar'), translations: Translations({
        EventsStrings.endsIn: 'ينتهي خلال {time}',
        EventsStrings.timeJoin: '{first} و{second}',
        EventsStrings.dayOne: 'يوم',
        EventsStrings.dayTwo: 'يومان',
        EventsStrings.days: '{count} أيام',
        EventsStrings.daysMany: '{count} يومًا',
        EventsStrings.hourOne: 'ساعة',
        EventsStrings.hours: '{count} ساعات',
        EventsStrings.hoursMany: '{count} ساعة',
      }));
      String ar(Duration to) {
        final e = item('a', 'live', const Duration(days: -30), to);
        return eventCountdown(e, EventHubState.live, now, locale: 'ar');
      }

      expect(ar(const Duration(days: 1)), 'ينتهي خلال يوم');
      expect(ar(const Duration(days: 2)), 'ينتهي خلال يومان');
      expect(ar(const Duration(days: 6, hours: 19, minutes: 5)), 'ينتهي خلال 6 أيام و19 ساعة');
      expect(ar(const Duration(days: 12)), 'ينتهي خلال 12 يومًا');
      expect(ar(const Duration(hours: 1, minutes: 0, seconds: 30)), 'ينتهي خلال ساعة');
    });
  });

  group('the list state', () {
    EventHubItem one() => item('weekly_star', 'live', const Duration(days: -1), const Duration(days: 1));

    test('the first load: loading, then the cards', () async {
      final hub = EventsHub(_Repo([Right([one()])]));
      final seen = <RequestState>[];
      hub.state.addListener(() => seen.add(hub.state.value.request));
      await hub.refresh();
      expect(seen, [RequestState.loading, RequestState.loaded]);
      expect(hub.state.value.items, hasLength(1));
    });

    test('an empty answer is the empty state', () async {
      final hub = EventsHub(_Repo([const Right(<EventHubItem>[])]));
      await hub.refresh();
      expect(hub.state.value.request, RequestState.empty);
    });

    test('a failed first load is the error state; a retry that works loads the cards', () async {
      final hub = EventsHub(_Repo([const Left(NetworkExceptions()), Right([one()])]));
      await hub.refresh();
      expect(hub.state.value.request, RequestState.error);
      await hub.refresh();
      expect(hub.state.value.request, RequestState.loaded);
    });

    test('a refresh that fails under cards keeps them and says so', () async {
      final hub = EventsHub(_Repo([Right([one()]), const Left(NetworkExceptions())]));
      await hub.refresh();
      await hub.refresh();
      expect(hub.state.value.request, RequestState.loaded);
      expect(hub.state.value.items, hasLength(1));
      expect(hub.refreshFailed.value, 1);
    });

    test('two refreshes at once ask the server once', () async {
      final repo = _Repo([Right([one()])]);
      final hub = EventsHub(repo);
      await Future.wait([hub.refresh(), hub.refresh()]);
      expect(repo.calls, 1);
    });
  });
}
