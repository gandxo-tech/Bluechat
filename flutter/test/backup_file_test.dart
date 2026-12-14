import 'dart:convert';
import 'dart:typed_data';

import 'package:bluechat/data/backup_file.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, dynamic> _snapshot() => <String, dynamic>{
  'v': 5,
  'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
  'contacts': <dynamic>[
    <String, dynamic>{
      'id': 'contact-1',
      'name': 'Awa',
      'pub': 'AAAA',
      'lastSeen': DateTime(2026, 12, 11).millisecondsSinceEpoch,
      'bio': '',
    },
  ],
  'messages': <dynamic>[
    <String, dynamic>{
      'id': 'm1',
      'text': 'Bonjour',
      'at': DateTime(2026, 12, 11).millisecondsSinceEpoch,
      'outgoing': true,
      'contactId': 'contact-1',
    },
    <String, dynamic>{
      'id': 'm2',
      'text': 'Salut',
      'at': DateTime(2026, 12, 11).millisecondsSinceEpoch,
      'outgoing': false,
      'contactId': 'contact-1',
    },
  ],
};

void main() {
  test('un bon mot de passe ouvre la sauvegarde, un mauvais non', () async {
    final AppState state = AppState(MemoryStore()..snapshot = _snapshot());
    await state.load();
    final Uint8List bytes = await BcBackupFile.encrypt(
      await state.buildBundle(includeIdentity: true),
      'mot-de-passe-solide-42',
    );

    expect(utf8.decode(bytes), isNot(contains('Bonjour')));

    final BackupPreview preview = await BcBackupFile.inspect(
      bytes,
      'mot-de-passe-solide-42',
    );
    expect(preview.summary.conversations, 1);
    expect(preview.summary.messages, 2);
    expect(preview.createdAt, isNotNull);

    await expectLater(
      BcBackupFile.decrypt(bytes, 'mauvais-mot-de-passe'),
      throwsA(
        isA<BackupException>().having(
          (BackupException error) => error.message,
          'message',
          contains('Mot de passe incorrect'),
        ),
      ),
    );
  });

  test('un fichier abîmé est refusé avec un message clair', () async {
    await expectLater(
      BcBackupFile.decrypt(
        Uint8List.fromList(utf8.encode('pas une sauvegarde')),
        'test1234',
      ),
      throwsA(
        isA<BackupException>().having(
          (BackupException error) => error.message,
          'message',
          contains('abîmé'),
        ),
      ),
    );

    final AppState state = AppState(MemoryStore()..snapshot = _snapshot());
    await state.load();
    final Uint8List bytes = await BcBackupFile.encrypt(
      await state.buildBundle(includeIdentity: true),
      'test1234',
    );
    final Uint8List cut = bytes.sublist(0, bytes.length ~/ 2);
    await expectLater(
      BcBackupFile.decrypt(cut, 'test1234'),
      throwsA(isA<BackupException>()),
    );
  });

  test('le nom du fichier porte la date', () {
    expect(
      BcBackupFile.fileName(DateTime(2026, 12, 12, 9, 30)),
      'bluechat-2026-12-12.bluechat',
    );
    expect(BcBackupFile.strength('abc'), 0);
    expect(BcBackupFile.strength('abcdefgh'), 1);
    expect(BcBackupFile.strength('motdepasse-solide-42'), greaterThanOrEqualTo(3));
  });

  test('restaurer ne touche à rien tant que rien n\'est appliqué', () async {
    final MemoryStore store = MemoryStore()..snapshot = _snapshot();
    final AppState state = AppState(store);
    await state.load();
    final Uint8List bytes = await BcBackupFile.encrypt(
      await state.buildBundle(includeIdentity: true),
      'test1234',
    );
    final int writes = store.writes.length;

    final BackupPreview preview = await BcBackupFile.inspect(bytes, 'test1234');
    expect(preview.summary.messages, 2);
    expect(store.writes.length, writes);
    expect(state.messages.length, 2);

    await expectLater(
      BcBackupFile.decrypt(bytes, 'faux'),
      throwsA(isA<BackupException>()),
    );
    expect(store.writes.length, writes);
    expect(state.messages.length, 2);
  });

  test('restaurer en fusion n\'écrase pas les discussions présentes', () async {
    final MemoryStore store = MemoryStore()..snapshot = _snapshot();
    final AppState state = AppState(store);
    await state.load();

    await state.applyBundle(<String, dynamic>{
      'v': 1,
      'contacts': <dynamic>[
        <String, dynamic>{
          'id': 'contact-2',
          'name': 'Koffi',
          'pub': 'BBBB',
          'lastSeen': DateTime(2026, 12, 11).millisecondsSinceEpoch,
          'bio': '',
        },
      ],
      'rooms': <dynamic>[],
      'messages': <dynamic>[
        <String, dynamic>{
          'id': 'm3',
          'text': 'Nouveau',
          'at': DateTime(2026, 12, 12).millisecondsSinceEpoch,
          'outgoing': false,
          'contactId': 'contact-2',
        },
      ],
      'prefs': <String, dynamic>{},
    }, replace: false);

    expect(state.messages.length, 3);
    expect(state.contacts.containsKey('contact-1'), isTrue);
    expect(state.contacts.containsKey('contact-2'), isTrue);
    expect(state.messages.any((dynamic m) => m.id == 'm1'), isTrue);
  });
}
