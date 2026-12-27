import 'package:easy_localization/src/localization.dart';
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:general/src/features/events/events_strings.dart';

/// The English the server gives the events tab (Modules/Events/Resources/i18n/app/en.json).
const Map<String, dynamic> eventsEnglish = {
  EventsStrings.events: 'Events',
  EventsStrings.sectionLive: 'Live now',
  EventsStrings.sectionUpcoming: 'Coming soon',
  EventsStrings.sectionEnded: 'Recently ended',
  EventsStrings.stateLive: 'Live now',
  EventsStrings.stateUpcoming: 'Upcoming',
  EventsStrings.stateEnded: 'Ended',
  EventsStrings.endsIn: 'Ends in {time}',
  EventsStrings.startsIn: 'Starts in {time}',
  EventsStrings.endedAgo: 'Ended {time} ago',
  EventsStrings.lessThanAMinute: 'less than a minute',
  EventsStrings.timeJoin: '{first} {second}',
  EventsStrings.dayOne: '1 day',
  EventsStrings.days: '{count} days',
  EventsStrings.hourOne: '1 hour',
  EventsStrings.hours: '{count} hours',
  EventsStrings.minuteOne: '1 minute',
  EventsStrings.minutes: '{count} minutes',
  EventsStrings.noEvents: 'No events at the moment',
  EventsStrings.noEventsMsg: 'Events will appear here when they start.',
  EventsStrings.couldNotLoad: "Couldn't load the events",
};

void loadEventsEnglish() => Localization.load(const Locale('en'), translations: Translations(eventsEnglish));
