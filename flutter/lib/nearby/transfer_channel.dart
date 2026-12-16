import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/bundle.dart';
import '../data/transfer.dart';
import 'nearby_transport.dart';

enum TransferStage {
  searching,
  connecting,
  waiting,
  sending,
  done,
  failed,
}

/// Transfert direct entre deux téléphones, par Bluetooth.
///
/// Le téléphone qui reçoit affiche un code à 6 chiffres et l'annonce dans son
/// nom Bluetooth. L'autre ne se connecte qu'au nom qui finit par ce code.
/// Les données passent chiffrées, en mémoire seulement, et ne sont écrites
/// qu'une fois le dernier morceau arrivé.
class TransferSession extends ChangeNotifier {
  TransferSession({
    required this.transport,
    required this.receiving,
    required this.code,
    required this.displayName,
    required this.buildBundle,
    required this.applyBundle,
    this.onDone,
  });

  final NearbyTransport transport;
  final bool receiving;
  final String code;
  final String displayName;
  final Future<Map<String, dynamic>> Function(TransferScope scope) buildBundle;
  final Future<void> Function(Map<String, dynamic> bundle) applyBundle;
  final Future<void> Function()? onDone;

  static const int chunkBytes = 12 * 1024;

  TransferStage stage = TransferStage.searching;
  String notice = 'Recherche d\'un téléphone tout près.';
  int total = 0;
  int sent = 0;
  int receivedConversations = 0;
  int messages = 0;
  bool get busy => stage != TransferStage.done && stage != TransferStage.failed;

  TransferScope scope = TransferScope.all;
  Map<String, dynamic>? _bundle;
  List<Map<String, dynamic>> _conversations = <Map<String, dynamic>>[];
  TransferPlan? _plan;
  TransferInbox? _inbox;

  StreamSubscription<NearbySignal>? _sub;
  String? _endpoint;
  String? _lostEndpoint;
  TransferHandshake? _handshake;
  TransferCipher? _cipher;
  bool _pumping = false;

  final Map<String, Completer<bool>> _waits = <String, Completer<bool>>{};
  int _chunkSeq = 0;

  Future<void> start() async {
    await transport.stop();
    _sub = transport.signals.listen(_onSignal);
    await transport.startTransfer(
      receiving ? TransferCode.advertisingName(code) : 'Bluechat-$displayName',
    );
    _set(TransferStage.searching, 'Cherche un téléphone tout près.');
    if (receiving) {
      _set(TransferStage.waiting, 'Attends l\'autre téléphone. Code : $code');
    }
  }

  Future<void> selectScope(TransferScope value) async {
    scope = value;
    _bundle = await buildBundle(value);
    _conversations = splitConversations(
      _bundle!,
      media: (_bundle!['media'] as Map<String, dynamic>?) ??
          <String, dynamic>{},
    );
    total = _conversations.length;
    notifyListeners();
  }

  void _set(TransferStage next, [String? text]) {
    stage = next;
    if (text != null) notice = text;
    notifyListeners();
  }

  Future<void> _onSignal(NearbySignal signal) async {
    switch (signal.type) {
      case 'endpointFound':
        if (!receiving &&
            _endpoint == null &&
            (TransferCode.codeFromName(signal.name) == code ||
                signal.id == _lostEndpoint)) {
          _lostEndpoint = null;
          _endpoint = signal.id;
          _set(TransferStage.connecting, 'Connexion au téléphone…');
          await transport.connect(signal.id);
        }
      case 'connectionInitiated':
        if (receiving) await transport.accept(signal.id);
      case 'connected':
        _endpoint = signal.id;
        _handshake ??= await TransferHandshake.create();
        await _send(<String, dynamic>{
          't': 'hello',
          'pub': _handshake!.publicKeyBase64,
          'role': receiving ? 'receive' : 'send',
        });
        _set(TransferStage.connecting, 'Accord de la clé…');
        // Si la clé est déjà prête (reconnexion), on reprend l'envoi.
        if (_cipher != null) {
          await _resume();
        }
      case 'disconnected':
        final String lost = signal.id.isEmpty ? (_endpoint ?? '') : signal.id;
        if (receiving) {
          _set(TransferStage.waiting, 'Connexion coupée. On attend le retour.');
        } else if (stage != TransferStage.done) {
          _endpoint = null;
          _cipher = null;
          _lostEndpoint = lost.isEmpty ? _lostEndpoint : lost;
          _set(
            TransferStage.searching,
            'Connexion coupée. Reprise automatique…',
          );
        }
      case 'connectionFailed':
      case 'error':
        if (stage != TransferStage.done) {
          _set(TransferStage.searching, 'On réessaie. Reste tout près.');
        }
      case 'payload':
        final String data = (signal.data['data'] as String?) ?? '';
        if (data.isEmpty) return;
        await _onPayload(signal.id, data);
    }
  }

  Future<void> _onPayload(String endpointId, String data) async {
    _endpoint = endpointId;
    Map<String, dynamic> frame;
    try {
      final Map<String, dynamic> clear =
          jsonDecode(data) as Map<String, dynamic>;
      if (clear['t'] == 'hello') {
        final String? peer = clear['pub'] as String?;
        if (peer == null) return;
        _handshake ??= await TransferHandshake.create();
        _cipher = await _handshake!.finish(peer);
        if (receiving) {
          _set(TransferStage.waiting, 'Prêt à recevoir.');
        } else {
          await _resume();
        }
        return;
      }
      final TransferCipher? cipher = _cipher;
      if (cipher == null) return;
      frame = await cipher.open(data);
    } on Object {
      return;
    }
    await _handle(frame);
  }

  Future<void> _handle(Map<String, dynamic> frame) async {
    switch (frame['t']) {
      case 'ready':
        _complete('ready');
      case 'begin':
        if (!receiving) return;
        _inbox = TransferInbox()
          ..begin(<String, dynamic>{
            'profile': frame['profile'],
            'visibility': frame['visibility'],
            'contacts': frame['contacts'],
            'rooms': frame['rooms'],
            'prefs': frame['prefs'],
            'createdAt': frame['createdAt'],
          });
        total = (frame['total'] as num?)?.toInt() ?? 0;
        receivedConversations = 0;
        _set(TransferStage.sending, 'Réception : 0 sur $total discussions.');
        await _send(<String, dynamic>{'t': 'ready'});
      case 'conv':
        if (!receiving || _inbox == null) return;
        final int index = (frame['i'] as num?)?.toInt() ?? 0;
        final int seq = (frame['seq'] as num?)?.toInt() ?? 0;
        final bool last = frame['last'] == true;
        final bool complete = _inbox!.addChunk(
          index,
          seq,
          last,
          (frame['data'] as String?) ?? '',
        );
        if (complete) {
          receivedConversations += 1;
          _set(
            TransferStage.sending,
            'Réception : $receivedConversations sur $total discussions.',
          );
        }
        await _send(<String, dynamic>{'t': 'convOk', 'i': index, 'done': complete});
      case 'convOk':
        final int index = (frame['i'] as num?)?.toInt() ?? -1;
        if (frame['done'] == true) {
          _plan?.acknowledge(index);
          sent = _plan?.cursor ?? sent;
          _set(
            TransferStage.sending,
            'Envoi : $sent sur $total discussions.',
          );
          _complete('conv:$index');
          await _pump();
        } else {
          _complete('chunk:$index:$_chunkSeq');
        }
      case 'end':
        if (!receiving || _inbox == null) return;
        final int expected = (frame['total'] as num?)?.toInt() ?? 0;
        final Map<String, dynamic>? bundle = _inbox!.finish(expected);
        if (bundle == null) {
          _set(TransferStage.failed, 'Transfert incomplet. Rien n\'a été écrit.');
          return;
        }
        await applyBundle(bundle);
        final BundleSummary summary = BundleSummary.of(bundle);
        messages = summary.messages;
        receivedConversations = summary.conversations;
        total = summary.conversations;
        _set(TransferStage.done, 'Transfert terminé.');
        await _send(<String, dynamic>{
          't': 'done',
          'conversations': summary.conversations,
          'messages': summary.messages,
        });
        await onDone?.call();
      case 'done':
        messages = (frame['messages'] as num?)?.toInt() ?? messages;
        total = (frame['conversations'] as num?)?.toInt() ?? total;
        _set(TransferStage.done, 'Transfert terminé.');
    }
  }

  /// Envoie le paquet, une discussion à la fois, avec reprise.
  Future<void> _resume() async {
    if (receiving || _cipher == null || _pumping) return;
    _bundle ??= await buildBundle(scope);
    _conversations = splitConversations(
      _bundle!,
      media: (_bundle!['media'] as Map<String, dynamic>?) ??
          <String, dynamic>{},
    );
    _plan ??= TransferPlan(_conversations);
    total = _plan!.total;
    _pumping = true;
    try {
      if (sent == 0) {
        await _send(<String, dynamic>{
          't': 'begin',
          'total': _plan!.total,
          'profile': _bundle!['profile'],
          'visibility': _bundle!['visibility'],
          'contacts': _bundle!['contacts'],
          'rooms': _bundle!['rooms'],
          'prefs': _bundle!['prefs'],
          'createdAt': _bundle!['createdAt'],
        });
        final bool ready = await _wait('ready', const Duration(seconds: 30));
        if (!ready) {
          _set(TransferStage.searching, 'On attend le téléphone. Reprise auto.');
          return;
        }
      }
      _set(TransferStage.sending, 'Envoi : ${_plan!.cursor} sur total.');
      await _pump();
      if (_plan!.done) {
        await _send(<String, dynamic>{'t': 'end', 'total': _plan!.total});
      }
    } finally {
      _pumping = false;
    }
  }

  Future<void> _pump() async {
    final TransferPlan? plan = _plan;
    final TransferCipher? cipher = _cipher;
    if (plan == null || cipher == null || receiving) return;
    while (!plan.done) {
      final int index = plan.cursor;
      final String json = jsonEncode(plan.conversations[index]);
      final List<int> bytes = utf8.encode(json);
      final int parts = (bytes.length / chunkBytes).ceil().clamp(1, 100000);
      for (int seq = 0; seq < parts; seq++) {
        final int start = seq * chunkBytes;
        final int end = (start + chunkBytes).clamp(0, bytes.length);
        _chunkSeq = seq;
        final String sealed = await cipher.seal(<String, dynamic>{
          't': 'conv',
          'i': index,
          'seq': seq,
          'last': seq == parts - 1,
          'data': base64Encode(bytes.sublist(start, end)),
        });
        if (_endpoint == null) return;
        await transport.send(_endpoint!, utf8.encode(sealed));
        if (seq < parts - 1) {
          final bool ok = await _wait(
            'chunk:$index:$seq',
            const Duration(seconds: 25),
          );
          if (!ok) return;
        }
      }
      final bool ok = await _wait('conv:$index', const Duration(seconds: 40));
      if (!ok) return;
    }
  }

  Future<bool> _wait(String key, Duration timeout) async {
    final Completer<bool> completer = Completer<bool>();
    _waits[key] = completer;
    try {
      return await completer.future.timeout(
        timeout,
        onTimeout: () {
          if (stage != TransferStage.done && _cipher != null) {
            unawaited(_resume());
          }
          return false;
        },
      );
    } finally {
      _waits.remove(key);
    }
  }

  void _complete(String key) {
    final Completer<bool>? waiter = _waits[key];
    if (waiter != null && !waiter.isCompleted) waiter.complete(true);
  }

  Future<void> _send(Map<String, dynamic> payload) async {
    final TransferCipher? cipher = _cipher;
    final String? endpoint = _endpoint;
    if (endpoint == null) return;
    if (payload['t'] != 'hello') {
      if (cipher == null) return;
      final String sealed = await cipher.seal(payload);
      await transport.send(endpoint, utf8.encode(sealed));
      return;
    }
    await transport.send(endpoint, utf8.encode(jsonEncode(payload)));
  }

  @override
  void dispose() {
    _sub?.cancel();
    transport.stop();
    super.dispose();
  }
}
