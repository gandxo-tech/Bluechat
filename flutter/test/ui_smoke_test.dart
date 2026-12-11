import 'package:bluechat/data/local_store.dart';
import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/onboarding_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore extends LocalStore {
  Map<String, dynamic>? snapshot;
  final List<Map<String, dynamic>> writes = <Map<String, dynamic>>[];

  @override
  Future<void> init() async {}

  @override
  Future<Map<String, dynamic>?> readSnapshot() async => snapshot;

  @override
  Future<void> writeSnapshot(Map<String, dynamic> value) async {
    snapshot = value;
    writes.add(value);
  }

  @override
  Future<List<BackupEntry>> listBackups() async => <BackupEntry>[];
}

void main() {
  testWidgets('entree : trois slides et le bouton final', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    bool finished = false;
    await tester.pumpWidget(
      MaterialApp(theme: Bc.theme(), home: OnboardingScreen(onFinish: () => finished = true)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('De téléphone'), findsWidgets);
    expect(find.text('Suivant'), findsOneWidget);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sans réseau'), findsWidgets);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Un pseudo'), findsWidgets);
    expect(find.text('Créer mon pseudo'), findsOneWidget);

    await tester.tap(find.text('Créer mon pseudo'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
  });

  testWidgets('conversation : en attente d un contact, envoi local', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 1,
        'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': 'Je code'},
        'visibility': 'visible',
        'messages': <dynamic>[],
      };
    final AppState state = AppState(store);
    await state.load();

    await tester.pumpWidget(
      MaterialApp(theme: Bc.theme(), home: ChatScreen(state: state)),
    );
    await tester.pumpAndSettle();

    expect(find.text('EN ATTENTE D\'UN CONTACT'), findsOneWidget);
    expect(find.text('Aucun message'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Salut, tu me reçois ?');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextButton).last);
    await tester.pumpAndSettle();

    expect(find.text('Salut, tu me reçois ?'), findsOneWidget);
    expect(find.text('en attente'), findsOneWidget);
    expect(state.messages.length, 1);
    expect(store.writes.isNotEmpty, isTrue);
  });
}
