import 'package:bluechat/data/models.dart';
import 'package:bluechat/widgets/message_bubble.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ChatMessage _message() => ChatMessage(
  id: 'm1',
  text: 'Salut Awa, tu es à portée ?',
  at: DateTime(2026, 12, 15, 9, 12),
  outgoing: false,
  state: MessageState.read,
  contactId: 'contact-1',
);

Widget _bubble({
  VoidCallback? onReply,
  VoidCallback? onPin,
  VoidCallback? onDelete,
  VoidCallback? onEdit,
}) {
  Bc.apply(Brightness.light);
  return MaterialApp(
    theme: Bc.theme(Brightness.light),
    home: Scaffold(
      body: Center(
        child: MessageBubble(
          message: _message(),
          onReply: onReply ?? () {},
          onPin: onPin ?? () {},
          onDelete: onDelete ?? () {},
          onEdit: onEdit ?? () {},
          onForward: () {},
          onCopy: () {},
          onSelect: () {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('glisser vers la droite au-delà de 50 répond au message', (
    WidgetTester tester,
  ) async {
    int replies = 0;
    await tester.pumpWidget(_bubble(onReply: () => replies++));
    await tester.pumpAndSettle();

    // Sous le seuil : rien.
    await tester.drag(find.text('Salut Awa, tu es à portée ?'), const Offset(30, 0));
    await tester.pumpAndSettle();
    expect(replies, 0);

    // Au-delà de 50 : la réponse est lancée.
    await tester.drag(find.text('Salut Awa, tu es à portée ?'), const Offset(70, 0));
    await tester.pumpAndSettle();
    expect(replies, 1);
    expect(SwipeToReply.threshold, 50);
  });

  testWidgets('appui long ouvre le menu, chaque action fait 46 de large', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_bubble());
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Salut Awa, tu es à portée ?'));
    await tester.pumpAndSettle();

    final Finder reply = find.byTooltip('Répondre');
    expect(reply, findsOneWidget);
    expect(tester.getSize(reply).width, 46);
    expect(find.byTooltip('Copier le texte'), findsOneWidget);
    expect(find.byTooltip('Épingler dans la conversation'), findsOneWidget);
    expect(find.byTooltip('Transférer'), findsOneWidget);
    expect(find.byTooltip('Supprimer pour moi'), findsOneWidget);
  });
}
