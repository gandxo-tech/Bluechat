import 'dart:convert';
import 'dart:math';

import 'package:bluechat/data/bundle.dart';
import 'package:bluechat/data/transfer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('code à 6 chiffres : génération et saisie propre', () {
    final String code = TransferCode.generate(Random(4));
    expect(code.length, 6);
    expect(TransferCode.isValid(code), isTrue);
    expect(TransferCode.normalize('12 34-56789'), '123456');
    expect(TransferCode.isValid('12345'), isFalse);
    expect(TransferCode.advertisingName('123456'), 'Bluechat-123456');
    expect(TransferCode.codeFromName('Bluechat-123456'), '123456');
    expect(TransferCode.codeFromName('Bluechat-Ismaël'), isNull);
  });

  test('la clé de transfert est la même des deux côtés', () async {
    final TransferHandshake a = await TransferHandshake.create();
    final TransferHandshake b = await TransferHandshake.create();
    final TransferCipher cipherA = await a.finish(b.publicKeyBase64);
    final TransferCipher cipherB = await b.finish(a.publicKeyBase64);

    final String sealed = await cipherA.seal(<String, dynamic>{
      't': 'conv',
      'i': 3,
      'data': 'bonjour',
    });
    final Map<String, dynamic> opened = await cipherB.open(sealed);
    expect(opened['i'], 3);
    expect(opened['data'], 'bonjour');
    expect(utf8.decode(utf8.encode(sealed)), isNot(contains('bonjour')));
  });

  test('un transfert interrompu laisse le téléphone intact', () {
    final TransferInbox inbox = TransferInbox()
      ..begin(<String, dynamic>{
        'profile': null,
        'visibility': 'visible',
        'contacts': <dynamic>[],
        'rooms': <dynamic>[],
        'prefs': <String, dynamic>{},
        'createdAt': 1,
      });
    final String first = jsonEncode(<String, dynamic>{
      'key': 'direct:a',
      'messages': <dynamic>[
        <String, dynamic>{'id': 'm1', 'text': 'un', 'at': 1},
      ],
    });
    final String second = jsonEncode(<String, dynamic>{
      'key': 'direct:b',
      'messages': <dynamic>[
        <String, dynamic>{'id': 'm2', 'text': 'deux', 'at': 2},
      ],
    });

    expect(inbox.addChunk(0, 0, true, base64Encode(utf8.encode(first))), isTrue);
    // Coupure ici : une seule discussion reçue sur deux.
    expect(inbox.finish(2), isNull);

    expect(
      inbox.addChunk(1, 0, true, base64Encode(utf8.encode(second))),
      isTrue,
    );
    final Map<String, dynamic>? bundle = inbox.finish(2);
    expect(bundle, isNotNull);
    expect((bundle!['messages'] as List<dynamic>).length, 2);
  });

  test('le transfert reprend à la discussion non confirmée', () {
    final TransferPlan plan = TransferPlan(<Map<String, dynamic>>[
      <String, dynamic>{'key': 'direct:a'},
      <String, dynamic>{'key': 'direct:b'},
      <String, dynamic>{'key': 'direct:c'},
    ]);
    plan.acknowledge(0);
    plan.acknowledge(1);
    plan.acknowledge(2);
    expect(plan.cursor, 3);
    expect(plan.done, isTrue);

    final TransferPlan cut = TransferPlan(<Map<String, dynamic>>[
      <String, dynamic>{'key': 'direct:a'},
      <String, dynamic>{'key': 'direct:b'},
    ]);
    cut.acknowledge(0);
    expect(cut.cursor, 1);
    // Un acquittement hors ordre ne fait pas avancer le curseur.
    cut.acknowledge(3);
    expect(cut.cursor, 1);
    expect(cut.current!['key'], 'direct:b');
  });

  test('les pièces jointes voyagent avec leur discussion', () {
    final Map<String, dynamic> bundle = <String, dynamic>{
      'kind': 'bluechat-bundle',
      'v': 1,
      'contacts': <dynamic>[],
      'rooms': <dynamic>[],
      'prefs': <String, dynamic>{},
      'messages': <dynamic>[
        <String, dynamic>{
          'id': 'm1',
          'kind': 'photo',
          'contact': 'a',
          'at': 2,
        },
        <String, dynamic>{
          'id': 'm2',
          'kind': 'text',
          'contact': 'b',
          'at': 1,
        },
      ],
      'media': <String, dynamic>{'m1': 'AAAA'},
    };
    final List<Map<String, dynamic>> conversations = splitConversations(
      bundle,
      media: bundle['media'] as Map<String, dynamic>,
    );
    expect(conversations.length, 2);
    final Map<String, dynamic> withPhoto = conversations.firstWhere(
      (Map<String, dynamic> item) => item['key'] == 'direct:a',
    );
    expect(
      ((withPhoto['messages'] as List<dynamic>).first as Map<String, dynamic>)[
          'media'],
      'AAAA',
    );

    final Map<String, dynamic>? assembled = assembleBundle(
      <String, dynamic>{
        'contacts': <dynamic>[],
        'rooms': <dynamic>[],
        'prefs': <String, dynamic>{},
        'createdAt': 1,
      },
      conversations,
      total: 2,
    );
    expect(assembled, isNotNull);
    expect((assembled!['media'] as Map<String, dynamic>)['m1'], 'AAAA');
    expect(
      ((assembled['messages'] as List<dynamic>).first
          as Map<String, dynamic>)
          .containsKey('media'),
      isFalse,
    );
  });

  test('le code saute les discussions déjà reçues', () {
    final TransferSessionState state = TransferSessionState(
      total: 4,
      scope: TransferScope.all,
    );
    state.done = 1;
    expect(state.remaining, 3);
    expect(state.progress, closeTo(0.25, 0.001));
  });
}
