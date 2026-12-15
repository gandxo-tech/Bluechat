import 'package:bluechat/data/models.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

AppState _withContact(MemoryStore store) {
  final AppState state = AppState(store, transport: FakeTransport());
  state.profile = const Profile(pseudo: 'Exaucé', bio: '');
  state.contacts = <String, NearbyContact>{
    'contact-1': NearbyContact(
      id: 'contact-1',
      name: 'Awa',
      publicKey: 'AAAA',
      lastSeen: DateTime(2026, 12, 11),
      bio: 'Cotonou',
    ),
  };
  return state;
}

void main() {
  test('palette claire : contraste lisible sur le fond et les bulles', () {
    Bc.apply(Brightness.light);
    expect(Bc.isDark, isFalse);
    expect(_contrast(Bc.white, Bc.bg), greaterThan(7));
    expect(_contrast(Bc.muted, Bc.bg), greaterThan(3.4));
    expect(_contrast(Bc.white, Bc.surface), greaterThan(7));
    expect(_contrast(Bc.outgoingText, Bc.outgoing), greaterThan(4.5));
    expect(_contrast(Bc.incomingText, Bc.incoming), greaterThan(7));
    expect(Bc.bg.computeLuminance(), greaterThan(0.7));
  });

  test('palette sombre : contraste et fond sombre', () {
    Bc.apply(Brightness.dark);
    expect(Bc.isDark, isTrue);
    expect(_contrast(Bc.white, Bc.bg), greaterThan(7));
    expect(_contrast(Bc.muted, Bc.bg), greaterThan(4));
    expect(_contrast(Bc.outgoingText, Bc.outgoing), greaterThan(4.5));
    expect(_contrast(Bc.incomingText, Bc.incoming), greaterThan(7));
    expect(Bc.bg.computeLuminance(), lessThan(0.1));
  });

  test('les deux thèmes Material suivent le bleu de la maison', () {
    final ThemeData light = Bc.theme(Brightness.light);
    final ThemeData dark = Bc.theme(Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.primary, const Color(0xFF1B4DE4));
    expect(dark.colorScheme.primary, const Color(0xFF3B6BFF));
    expect(light.scaffoldBackgroundColor.computeLuminance(), greaterThan(0.7));
    expect(dark.scaffoldBackgroundColor.computeLuminance(), lessThan(0.1));
  });

  test('apparence, taille du texte et notifications sont enregistrées', () async {
    final MemoryStore store = MemoryStore();
    final AppState state = _withContact(store);

    await state.setThemeMode(BcThemeMode.light);
    await state.setTextSize(BcTextSize.large);
    await state.setNotifications(false);

    expect(state.themeMode, BcThemeMode.light);
    expect(store.snapshot?['appearance'], 'light');
    expect(store.snapshot?['textSize'], 'large');
    expect(store.snapshot?['notifications'], false);

    final AppState reloaded = AppState(store, transport: FakeTransport());
    await reloaded.load();
    expect(reloaded.themeMode, BcThemeMode.light);
    expect(reloaded.textSize, BcTextSize.large);
    expect(reloaded.notifications, isFalse);
    expect(BcTextSize.large.factor, greaterThan(BcTextSize.normal.factor));
  });

  test('épingler, archiver, muet et non lu se retrouvent dans la liste', () async {
    final MemoryStore store = MemoryStore();
    final AppState state = _withContact(store);
    await state.sendText('Bonjour', contactId: 'contact-1');

    expect(state.conversations.length, 1);
    expect(state.conversations.first.title, 'Awa');
    expect(state.conversations.first.pinned, isFalse);

    await state.setPinned(contactId: 'contact-1');
    expect(state.conversations.first.pinned, isTrue);

    await state.setMuted(contactId: 'contact-1', value: true);
    expect(state.conversations.first.muted, isTrue);

    await state.setUnread(contactId: 'contact-1');
    expect(state.unreadFor(contactId: 'contact-1'), 1);

    await state.markConversationRead(contactId: 'contact-1');
    expect(state.unreadFor(contactId: 'contact-1'), 0);

    await state.setArchived(contactId: 'contact-1');
    expect(state.conversations.first.archived, isTrue);

    final AppState reloaded = AppState(store, transport: FakeTransport());
    await reloaded.load();
    expect(reloaded.prefsFor(contactId: 'contact-1').pinned, isTrue);
    expect(reloaded.prefsFor(contactId: 'contact-1').muted, isTrue);
    expect(reloaded.prefsFor(contactId: 'contact-1').archived, isTrue);
  });

  test('brouillon par conversation, renommage et blocage', () async {
    final MemoryStore store = MemoryStore();
    final AppState state = _withContact(store);

    await state.setDraft(contactId: 'contact-1', draft: 'Message à finir');
    expect(state.prefsFor(contactId: 'contact-1').draft, 'Message à finir');
    expect(state.conversations.first.draft, 'Message à finir');

    await state.renameContact('contact-1', 'Awa du quartier');
    expect(state.contactName('contact-1'), 'Awa du quartier');
    expect(state.conversations.first.title, 'Awa du quartier');

    await state.setBlocked('contact-1', true);
    expect(state.isBlocked('contact-1'), isTrue);
    expect(state.blockedContacts.length, 1);
    expect(state.conversations, isEmpty);

    await state.setBlocked('contact-1', false);
    expect(state.conversations.length, 1);
  });

  test('supprimer une conversation efface ses messages et ses réglages', () async {
    final MemoryStore store = MemoryStore();
    final AppState state = _withContact(store);
    await state.sendText('Un', contactId: 'contact-1');
    await state.sendText('Deux', contactId: 'contact-1');
    await state.setPinned(contactId: 'contact-1');

    await state.deleteConversation(contactId: 'contact-1');
    expect(state.messagesFor(contactId: 'contact-1'), isEmpty);
    expect(state.prefsFor(contactId: 'contact-1').pinned, isFalse);
  });

  test('épingler un message et sélection multiple', () async {
    final MemoryStore store = MemoryStore();
    final AppState state = _withContact(store);
    await state.sendText('Un', contactId: 'contact-1');
    await state.sendText('Deux', contactId: 'contact-1');

    final String first = state.messages.first.id;
    await state.togglePinMessage(first);
    expect(state.messages.first.pinned, isTrue);

    await state.deleteMessages(<String>[first]);
    expect(state.messages.length, 1);
    expect(state.messages.first.text, 'Deux');
  });
}
