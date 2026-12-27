import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'events_texts.dart';

/// The keys of the events tab are the feature's own names (`event_...`), never a sentence: an English sentence is a key another feature may
/// also use with a different Arabic. Every key has its English in the test copy of the server file.
void main() {
  final source = File('lib/src/features/events/events_strings.dart').readAsStringSync();
  final keys = RegExp(r'static const String \w+ = "([^"]+)";').allMatches(source).map((m) => m.group(1)!).toList();

  test('every key is an event_ name', () {
    expect(keys, isNotEmpty);
    expect(keys.where((k) => !RegExp(r'^event_[a-z_]+$').hasMatch(k)), isEmpty);
  });

  test('every key is used once', () => expect(keys.toSet().length, keys.length));

  test('English reads full words: the keys English never shows are only the Arabic-only shapes', () {
    final englishless = keys.where((k) => !eventsEnglish.containsKey(k)).toList();
    expect(englishless.every((k) => k.endsWith('_two') || k.endsWith('_many')), isTrue, reason: '$englishless');
    expect(eventsEnglish.values.where((v) => v is String && RegExp(r'\d[dhm]\b').hasMatch(v)), isEmpty);
  });
}
