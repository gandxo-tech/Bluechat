import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../data/attachments.dart';
import '../data/emoji_sticker.dart';
import '../data/emojis.dart';
import '../data/format.dart';
import '../data/haptics.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import '../widgets/emoji_picker.dart';
import '../data/stickers.dart';
import '../widgets/message_bubble.dart';
import '../widgets/reply_bar.dart';
import '../data/comfort.dart';
import 'media_screen.dart';
import '../screens/media_viewer_screen.dart';
import '../widgets/safety_bar.dart';
import '../widgets/pinned_sheet.dart';
import '../widgets/sticker_keyboard.dart';
import '../widgets/transfer_sheet.dart';
import 'sticker_pack_screens.dart';
import '../widgets/send_sheets.dart';
import '../widgets/bc_states.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.state,
    required this.contactId,
    this.focusMessageId,
    super.key,
  });

  final AppState state;
  final String contactId;
  final String? focusMessageId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _field = TextEditingController();
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();
  final Map<String, GlobalKey> _keys = <String, GlobalKey>{};
  Timer? _draftTimer;

  bool _searching = false;
  String _query = '';
  String? _highlight;
  ChatMessage? _replyingTo;
  ChatMessage? _editing;
  bool _selectionMode = false;
  final Set<String> _selected = <String>{};
  bool _markingRead = false;
  bool _emojiOpen = false;
  bool _stickerOpen = false;

  AppState get _state => widget.state;
  String get _contactId => widget.contactId;

  List<ChatMessage> get _messages => _state.messagesFor(contactId: _contactId);

  List<ChatMessage> get _shown {
    if (_query.isEmpty) return _messages;
    final String q = _query.toLowerCase();
    return _messages.where((ChatMessage item) {
      if (item.deleted) return false;
      return item.text.toLowerCase().contains(q) ||
          (item.fileName ?? '').toLowerCase().contains(q);
    }).toList();
  }

  List<ChatMessage> get _pinned =>
      _state.pinnedFor(contactId: _contactId);

  @override
  void initState() {
    super.initState();
    _state.addListener(_onState);
    _state.mesh.addListener(_onState);
    _state.activeThread = AppState.conversationKey(contactId: _contactId);
    _field.text = _state.prefsFor(contactId: _contactId).draft;
    _field.addListener(_onTyping);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _jumpToEnd();
      await _state.markConversationRead(contactId: _contactId);
      await _state.resumeTransfers();
      final String? focusId = widget.focusMessageId;
      if (focusId != null) {
        final ChatMessage? target = _messages
            .where((ChatMessage item) => item.id == focusId)
            .firstOrNull;
        if (target != null) await _scrollTo(target);
      }
    });
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _saveDraft(_field.text);
    _state.removeListener(_onState);
    _state.mesh.removeListener(_onState);
    if (_state.activeThread ==
        AppState.conversationKey(contactId: _contactId)) {
      _state.activeThread = null;
    }
    _field.dispose();
    _search.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTyping() {
    _draftTimer?.cancel();
    _draftTimer = Timer(
      const Duration(milliseconds: 500),
      () => _saveDraft(_field.text),
    );
    setState(() {});
  }

  void _saveDraft(String text) {
    _state.setDraft(contactId: _contactId, draft: text);
  }

  void _onState() {
    if (!mounted) return;
    setState(() {});
    final bool unread = _messages.any(
      (ChatMessage item) => !item.outgoing && item.state != MessageState.read,
    );
    if (unread && !_markingRead && !_searching) {
      _markingRead = true;
      _state
          .markConversationRead(contactId: _contactId)
          .whenComplete(() => _markingRead = false);
    }
  }

  void _jumpToEnd() {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  Future<void> _openPinnedSheet() async {
    await showPinnedSheet(
      context,
      pinned: _pinned,
      authorOf: (ChatMessage message) => message.outgoing
          ? 'Moi'
          : (_state.contactName(message.contactId) ?? 'Contact'),
      onOpen: (ChatMessage message) => _scrollTo(message),
      onUnpin: (ChatMessage message) => _state.togglePinMessage(message.id),
      onUnpinAll: () => _state.unpinAll(contactId: _contactId),
    );
  }

  /// Nom affiché dans une citation : « Moi » ou le nom du contact.
  String _authorOf(ChatMessage message) => message.outgoing
      ? 'Moi'
      : (_state.contactName(message.contactId) ?? 'Quelqu\'un');

  /// Ouvre le message cité, ou le dit s'il n'est plus sur ce téléphone.
  Future<void> _openQuoted(ChatMessage message) async {
    final ChatMessage? original = message.replyToId == null
        ? null
        : _messages
              .where((ChatMessage item) => item.id == message.replyToId)
              .firstOrNull;
    if (original == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Ce message n\'est plus là')),
        );
      return;
    }
    if (original.deleted) return;
    await _scrollTo(original);
  }

  Future<void> _scrollTo(ChatMessage message) async {
    setState(() => _highlight = message.id);
    final GlobalKey? key = _keys[message.id];
    final BuildContext? target = key?.currentContext;
    if (target != null) {
      await Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 160),
        alignment: 0.4,
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (mounted) setState(() => _highlight = null);
  }

  Future<void> _confirmDeleteForAll(ChatMessage message) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Effacer pour tout le monde ?'),
        content: const Text(
          'Le message disparaîtra aussi sur l\'autre téléphone. '
          'Cette action ne revient pas.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Effacer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _state.deleteForAll(message.id);
  }

  Future<void> _send() async {
    final String text = _field.text;
    if (text.trim().isEmpty) return;
    final ChatMessage? editing = _editing;
    if (editing != null) {
      _field.clear();
      setState(() => _editing = null);
      await _state.editMessage(editing.id, text);
      return;
    }
    final String? replyId = _replyingTo?.id;
    _field.clear();
    _field.text = '';
    setState(() => _replyingTo = null);
    await _state.sendText(text, contactId: _contactId, replyToId: replyId);
    BcHaptics.sent();
    await _state.setDraft(contactId: _contactId, draft: '');
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
  }

  void _toggleEmoji() {
    FocusScope.of(context).unfocus();
    setState(() {
      _emojiOpen = !_emojiOpen;
      _stickerOpen = false;
    });
  }

  void _toggleStickers() {
    FocusScope.of(context).unfocus();
    setState(() {
      _stickerOpen = !_stickerOpen;
      _emojiOpen = false;
    });
  }

  Future<void> _sendStickerItem(StickerItem item) async {
    setState(() => _stickerOpen = false);
    await _state.sendSticker(item, contactId: _contactId);
    if (!mounted) return;
    setState(() {});
    await Future<void>.delayed(const Duration(milliseconds: 80));
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
  }

  Future<void> _installPack(ChatMessage message) async {
    final String? path = message.filePath;
    if (path == null) return;
    try {
      final StickerPack pack = await _state.stickers.importPack(
        await File(path).readAsBytes(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('Paquet « ${pack.name} » installé.')),
        );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Ce paquet ne peut pas être installé.')),
        );
    }
  }

  void _insertEmoji(String char) {
    _field.value = insertEmojiAtCursor(_field.value, char);
    _state.rememberEmoji(char);
    setState(() {});
  }

  Future<void> _sendSticker(String first, String second) async {
    try {
      final String path = await renderEmojiSticker(_state, first, second);
      final StickerItem item = await _state.stickers.addMix(
        await File(path).readAsBytes(),
      );
      await _state.sendSticker(item, contactId: _contactId);
      if (!mounted) return;
      setState(() {});
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      );
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Autocollant envoyé.')));
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Autocollant impossible à créer.')),
        );
    }
  }

  void _toggleSelection(ChatMessage message) {
    setState(() {
      _selectionMode = true;
      if (!_selected.remove(message.id)) _selected.add(message.id);
      if (_selected.isEmpty) _selectionMode = false;
    });
  }

  Future<void> _copySelected() async {
    final List<ChatMessage> picked = _messages
        .where((ChatMessage item) => _selected.contains(item.id))
        .toList();
    final String text = picked
        .map(
          (ChatMessage item) =>
              item.text.isEmpty ? BcFormat.preview(item) : item.text,
        )
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text('${picked.length} message(s) copié(s).')),
      );
    setState(() {
      _selected.clear();
      _selectionMode = false;
    });
  }

  Future<void> _forwardMessages(List<ChatMessage> picked) async {
    if (picked.isEmpty) return;
    final List<String>? targets = await pickTransferTargets(context, _state);
    if (targets == null || targets.isEmpty || !mounted) return;
    final List<String> names = await _state.transferMessages(
      picked.map((ChatMessage item) => item.id).toList(),
      targets,
    );
    if (!mounted) return;
    final String label = names.isEmpty ? 'destinataire' : names.join(', ');
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text('Transféré à $label.')));
  }

  Future<void> _deleteSelected() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Supprimer ces messages ?'),
        content: Text(
          '${_selected.length} message(s) seront supprimés de ce téléphone seulement.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Supprimer', style: TextStyle(color: Bc.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final int count = await _state.deleteOwnMessages(_selected.toList());
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selectionMode = false;
    });
    if (count == 0) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Suppression impossible : ce message est reçu.'),
          ),
        );
    }
  }

  Future<void> _attachmentMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 12),
            _Option(
              icon: BcIconName.gallery,
              label: 'Photo de la galerie',
              onTap: () {
                Navigator.of(sheet).pop();
                _pickPhoto(ImageSource.gallery);
              },
            ),
            _Option(
              icon: BcIconName.gallery,
              label: 'Plusieurs photos (10)',
              onTap: () {
                Navigator.of(sheet).pop();
                _pickAlbum();
              },
            ),
            _Option(
              icon: BcIconName.camera,
              label: 'Photo de l\'appareil',
              onTap: () {
                Navigator.of(sheet).pop();
                _pickPhoto(ImageSource.camera);
              },
            ),
            _Option(
              icon: BcIconName.file,
              label: 'Fichier',
              onTap: () {
                Navigator.of(sheet).pop();
                _pickFile();
              },
            ),
            _Option(
              icon: BcIconName.mic,
              label: 'Note vocale',
              onTap: () {
                Navigator.of(sheet).pop();
                showVoiceRecorder(context, _state, contactId: _contactId);
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  void _tooLarge() {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('Trop lourd pour le Bluetooth. Limite : 4 Mo.'),
        ),
      );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final PickedAttachment? picked = await pickPhotoAttachment(
        _state,
        source,
      );
      if (picked == null || !mounted) return;
      await showAttachmentPreview(
        context,
        _state,
        picked,
        contactId: _contactId,
      );
    } on AttachmentTooLarge {
      _tooLarge();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Photo impossible à lire.')),
        );
    }
  }

  Future<void> _pickAlbum() async {
    try {
      final List<XFile> picked = await ImagePicker().pickMultiImage(
        limit: 10,
      );
      if (picked.isEmpty) return;
      final String dir = await _state.store.attachmentsDir();
      final List<String> paths = <String>[];
      final List<int> sizes = <int>[];
      for (int i = 0; i < picked.length; i += 1) {
        final Uint8List raw = await picked[i].readAsBytes();
        final img.Image? decoded = img.decodeImage(raw);
        img.Image image = decoded ?? img.Image(width: 1, height: 1);
        if (decoded != null &&
            (image.width > 1600 || image.height > 1600)) {
          final bool wider = image.width >= image.height;
          image = img.copyResize(
            image,
            width: wider ? 1600 : null,
            height: wider ? null : 1600,
          );
        }
        final Uint8List bytes = decoded == null
            ? raw
            : Uint8List.fromList(img.encodeJpg(image, quality: 80));
        if (bytes.length > maxAttachmentBytes) {
          throw AttachmentTooLarge(bytes.length);
        }
        final String path =
            '$dir/album-${DateTime.now().microsecondsSinceEpoch}-$i.jpg';
        await File(path).writeAsBytes(bytes, flush: true);
        paths.add(path);
        sizes.add(bytes.length);
      }
      final String caption = _field.text.trim();
      _field.clear();
      await _state.sendAlbum(
        paths: paths,
        sizes: sizes,
        caption: caption,
        contactId: _contactId,
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Photos impossibles à lire.')),
        );
    }
  }

  String _disappearLabel(int seconds) => switch (seconds) {
    90 => '90 secondes',
    86400 => '24 heures',
    604800 => '7 jours',
    _ => 'un moment',
  };

  Future<void> _sendLocation() async {
    final ({double lat, double lng})? position = await Comfort.location();
    if (!mounted) return;
    if (position == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Position indisponible. Vérifie l\'autorisation.'),
          ),
        );
      return;
    }
    await _state.sendLocation(
      lat: position.lat,
      lng: position.lng,
      contactId: _contactId,
    );
  }

  Future<void> _disappearMenu() async {
    final ChatPrefs pref = _state.prefsFor(contactId: _contactId);
    const Map<int, String> choices = <int, String>{
      0: 'Désactivé',
      90: '90 secondes après lecture',
      86400: '24 heures après lecture',
      604800: '7 jours après lecture',
    };
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 14, 18, 6),
              child: Text(
                'Messages qui disparaissent',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                'La suppression se fait sur ce téléphone seulement. '
                'L\'autre téléphone garde sa copie.',
                style: TextStyle(fontSize: 11.5, color: Bc.muted),
              ),
            ),
            for (final MapEntry<int, String> entry in choices.entries)
              ListTile(
                dense: true,
                leading: BcIcon(
                  name: entry.key == pref.disappearSeconds
                      ? BcIconName.radioOn
                      : BcIconName.radioOff,
                  size: 17,
                  color: entry.key == pref.disappearSeconds
                      ? Bc.blueSoft
                      : Bc.muted,
                ),
                title: Text(entry.value),
                onTap: () async {
                  Navigator.of(sheet).pop();
                  await _state.setDisappear(
                    contactId: _contactId,
                    seconds: entry.key,
                  );
                  if (mounted) setState(() {});
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFile() async {
    try {
      final PickedAttachment? picked = await pickFileAttachment(_state);
      if (picked == null || !mounted) return;
      await showAttachmentPreview(
        context,
        _state,
        picked,
        contactId: _contactId,
      );
    } on AttachmentTooLarge {
      _tooLarge();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Fichier impossible à lire.')),
        );
    }
  }

  Future<void> _openContactSheet() async {
    final NearbyContact? contact = _state.contacts[_contactId];
    if (contact == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BcAvatar(
                    pseudo: _state.contactName(_contactId) ?? '?',
                    photoPath: contact.photoPath,
                    size: 54,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _state.contactName(_contactId) ?? 'Contact',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          contact.bio.isEmpty
                              ? 'Pas de bio partagée.'
                              : contact.bio,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Bc.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _InfoLine('Code du téléphone', contact.fingerprint),
              _InfoLine('Ton code', _state.myFingerprint ?? 'pas encore créé'),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Un code court qui identifie le téléphone de ton contact. S\'il est identique des deux côtés, c\'est bien lui.',
                  style: TextStyle(fontSize: 11, color: Bc.muted, height: 1.45),
                ),
              ),
              _InfoLine('Identifiant', contact.id.toUpperCase()),
              _InfoLine('Vu', BcFormat.relative(contact.lastSeen)),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: BcGhost(
                      label: 'Renommer',
                      icon: BcIconName.edit,
                      expand: true,
                      onPressed: () {
                        Navigator.of(sheet).pop();
                        _rename();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BcGhost(
                      label: _state.isBlocked(_contactId)
                          ? 'Débloquer'
                          : 'Bloquer',
                      icon: BcIconName.userX,
                      danger: !_state.isBlocked(_contactId),
                      expand: true,
                      onPressed: () async {
                        await _state.setBlocked(
                          _contactId,
                          !_state.isBlocked(_contactId),
                        );
                        if (sheet.mounted) Navigator.of(sheet).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context)
                          ..clearSnackBars()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                _state.isBlocked(_contactId)
                                    ? 'Contact bloqué. Ses messages seront ignorés.'
                                    : 'Contact débloqué.',
                              ),
                            ),
                          );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _rename() async {
    final TextEditingController controller = TextEditingController(
      text: _state.contactName(_contactId) ?? '',
    );
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Renommer ce contact'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: const InputDecoration(hintText: 'Nom local'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await _state.renameContact(_contactId, value);
  }

  Future<void> _conversationMenu() async {
    final ChatPrefs pref = _state.prefsFor(contactId: _contactId);
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 10),
            _Option(
              icon: BcIconName.kid,
              label: 'Profil du contact',
              onTap: () {
                Navigator.of(sheet).pop();
                _openContactSheet();
              },
            ),
            _Option(
              icon: BcIconName.search,
              label: 'Chercher dans la conversation',
              onTap: () {
                Navigator.of(sheet).pop();
                setState(() => _searching = true);
              },
            ),
            _Option(
              icon: BcIconName.gallery,
              label: 'Médias, liens et docs',
              onTap: () {
                Navigator.of(sheet).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MediaScreen(
                      state: _state,
                      contactId: _contactId,
                    ),
                  ),
                );
              },
            ),
            _Option(
              icon: BcIconName.pin,
              label: 'Envoyer ma position',
              onTap: () {
                Navigator.of(sheet).pop();
                _sendLocation();
              },
            ),
            _Option(
              icon: BcIconName.clock,
              label: 'Messages qui disparaissent',
              onTap: () {
                Navigator.of(sheet).pop();
                _disappearMenu();
              },
            ),
            _Option(
              icon: pref.muted ? BcIconName.bell : BcIconName.bellOff,
              label: pref.muted
                  ? 'Réactiver les notifications'
                  : 'Mettre en sourdine',
              onTap: () async {
                Navigator.of(sheet).pop();
                await _state.setMuted(
                  contactId: _contactId,
                  value: !pref.muted,
                );
              },
            ),
            _Option(
              icon: BcIconName.archive,
              label: pref.archived ? 'Sortir des archives' : 'Archiver',
              onTap: () async {
                Navigator.of(sheet).pop();
                await _state.setArchived(
                  contactId: _contactId,
                  value: !pref.archived,
                );
              },
            ),
          ],
        ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<ChatMessage> shown = _shown;
    final NearbyContact? contact = _state.contacts[_contactId];
    final String title = _state.contactName(_contactId) ?? 'Contact Bluechat';
    final List<ChatMessage> pinned = _pinned;

    if (_selectionMode) {
      return Scaffold(
        body: GridBackground(
          child: SafeArea(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
                  child: Row(
                    children: <Widget>[
                      IconButton(
                        onPressed: () => setState(() {
                          _selectionMode = false;
                          _selected.clear();
                        }),
                        tooltip: 'Quitter la sélection',
                        icon: BcIcon(name: BcIconName.close, color: Bc.white),
                      ),
                      Expanded(
                        child: Text(
                          '${_selected.length} sélectionné(s)',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _selected.isEmpty
                            ? null
                            : () => _forwardMessages(
                                _messages
                                    .where(
                                      (ChatMessage item) =>
                                          _selected.contains(item.id),
                                    )
                                    .toList(),
                              ),
                        tooltip: 'Transférer',
                        icon: BcIcon(name: BcIconName.send, color: Bc.white),
                      ),
                      IconButton(
                        onPressed: _selected.isEmpty ? null : _copySelected,
                        tooltip: 'Copier',
                        icon: BcIcon(name: BcIconName.copy, color: Bc.white),
                      ),
                      IconButton(
                        onPressed: _selected.isEmpty ? null : _deleteSelected,
                        tooltip: 'Supprimer',
                        icon: BcIcon(name: BcIconName.trash, color: Bc.red),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _thread(shown, contact)),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !_selectionMode && !_searching && _query.isEmpty && !_emojiOpen,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        // 1. Le clavier, 2. la recherche, 3. seulement l'écran.
        final bool typing =
            FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null;
        if (MediaQuery.of(context).viewInsets.bottom > 0 ||
            _focus.hasFocus ||
            typing) {
          FocusScope.of(context).unfocus();
          return;
        }
        if (_emojiOpen) {
          setState(() => _emojiOpen = false);
          return;
        }
        setState(() {
          if (_selectionMode) {
            _selectionMode = false;
            _selected.clear();
          } else {
            _searching = false;
            _query = '';
            _search.clear();
          }
        });
      },
      child: Scaffold(
        body: GridBackground(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: <Widget>[
                        BcIconButton(
                          icon: BcIconName.chevronLeft,
                          semanticLabel: 'Retour',
                          tooltip: 'Retour',
                          onTap: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 4),
                        Stack(
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            BcAvatar(
                              pseudo: title.isEmpty
                                  ? '?'
                                  : title.substring(0, 1),
                              photoPath: _state.contactPhotoFor(_contactId),
                              size: 38,
                            ),
                            Positioned(
                              right: 0,
                              bottom: 1,
                              child: Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Bc.green,
                                  border: Border.all(
                                    color: Bc.surface,
                                    width: 2.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Bc.base.copyWith(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                  color: Bc.white,
                                ),
                              ),
                              Text(
                                'À portée',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Bc.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        BcIconButton(
                          icon: BcIconName.more,
                          tooltip: 'Options',
                          semanticLabel: 'Options',
                          onTap: _conversationMenu,
                        ),
                      ],
                    ),
                  ),
                ),
                BcProgressLine(active: _state.loading),
                if (_state.contacts.containsKey(_contactId) &&
                    _state.mesh.endpointForContact(_contactId) == null)
                  const BcOfflineLine(),
                SafetyBar(
                  state: _state,
                  threadKey: AppState.conversationKey(contactId: _contactId),
                ),
                if (_state.prefsFor(contactId: _contactId).disappearSeconds >
                    0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: Row(
                      children: <Widget>[
                        BcIcon(
                          name: BcIconName.clock,
                          size: 12,
                          color: Bc.muted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Les messages disparaissent au bout de '
                          '${_disappearLabel(_state.prefsFor(contactId: _contactId).disappearSeconds)}.',
                          style: TextStyle(fontSize: 10.5, color: Bc.muted),
                        ),
                      ],
                    ),
                  ),
                if (_searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
                    child: TextField(
                      controller: _search,
                      autofocus: true,
                      onChanged: (String value) =>
                          setState(() => _query = value),
                      style: const TextStyle(fontSize: 13.5),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Chercher dans la conversation',
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(12),
                          child: BcIcon(
                            name: BcIconName.search,
                            size: 17,
                            color: Bc.muted,
                          ),
                        ),
                        suffixIcon: _query.isEmpty
                            ? null
                            : Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Center(
                                  child: Text(
                                    '${shown.length}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Bc.muted,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                if (pinned.isNotEmpty && !_searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                    child: InkWell(
                      onTap: () => _openPinnedSheet(),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Bc.blue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Bc.blue.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            BcIcon(
                              name: BcIconName.pin,
                              size: 14,
                              color: Bc.blueSoft,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    '${pinned.length} épinglé${pinned.length > 1 ? 's' : ''}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Bc.blueSoft,
                                    ),
                                  ),
                                  Text(
                                    pinned.first.text.isEmpty
                                        ? 'Pièce jointe épinglée'
                                        : pinned.first.text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Bc.blueSoft,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            BcIcon(
                              name: BcIconName.more,
                              size: 14,
                              color: Bc.blueSoft,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: shown.isEmpty
                      ? _Empty(
                          searching: _query.isNotEmpty,
                          query: _query,
                          onOpenContact: _openContactSheet,
                          onClear: () {
                            _search.clear();
                            setState(() {
                              _query = '';
                              _searching = false;
                            });
                          },
                        )
                      : _thread(shown, contact),
                ),
                if (_editing != null)
                  _EditBar(
                    message: _editing!,
                    onCancel: () {
                      setState(() => _editing = null);
                      _field.clear();
                    },
                    onSave: _field.text.trim().isEmpty ? null : _send,
                  ),
                if (_replyingTo != null && _editing == null)
                  BcReplyBar(
                    name: _authorOf(_replyingTo!),
                    text: _replyingTo!.quoteText,
                    onClose: () => setState(() => _replyingTo = null),
                  ),
                if (_stickerOpen)
                  StickerKeyboard(
                    store: _state.stickers,
                    onPick: _sendStickerItem,
                    onClose: () => setState(() => _stickerOpen = false),
                    onCreatePack: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) =>
                              StickerPackGalleryScreen(state: _state),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                  ),
                _Composer(
                  field: _field,
                  focusNode: _focus,
                  canSend: _field.text.trim().isNotEmpty,
                  emojiOpen: _emojiOpen,
                  stickerOpen: _stickerOpen,
                  onSend: _send,
                  onAttach: _attachmentMenu,
                  onEmoji: _toggleEmoji,
                  onStickers: _toggleStickers,
                  onTyping: () {
                    if (_emojiOpen || _stickerOpen) {
                      setState(() {
                        _emojiOpen = false;
                        _stickerOpen = false;
                      });
                    }
                  },
                ),
                if (_emojiOpen)
                  EmojiPicker(
                    onEmoji: _insertEmoji,
                    onSticker: _sendSticker,
                    onClose: () => setState(() => _emojiOpen = false),
                    recents: _state.recentEmojis,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _thread(List<ChatMessage> shown, NearbyContact? contact) {
    final List<Widget> children = <Widget>[];
    for (int index = 0; index < shown.length; index++) {
      final ChatMessage message = shown[index];
      if (message.albumId != null) {
        final List<ChatMessage> album = shown
            .where((ChatMessage item) => item.albumId == message.albumId)
            .toList();
        if (album.isNotEmpty && album.first.id == message.id) {
          children.add(_AlbumGroup(messages: album));
        }
        continue;
      }
      final ChatMessage? previous = index == 0 ? null : shown[index - 1];
      final bool newDay =
          previous == null || !BcFormat.sameDay(previous.at, message.at);
      final bool grouped =
          previous != null &&
          !newDay &&
          previous.outgoing == message.outgoing &&
          previous.kind != MessageKind.system &&
          message.kind != MessageKind.system &&
          message.at.difference(previous.at).inMinutes < 4;
      if (newDay) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Bc.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : const Color(0xFFEEF3FA),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  BcFormat.separator(message.at),
                  style: TextStyle(
                    fontSize: 11,
                    color: Bc.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      final GlobalKey key = _keys.putIfAbsent(message.id, () => GlobalKey());
      children.add(
        MessageBubble(
          key: key,
          message: message,
          grouped: grouped,
          selected: _selected.contains(message.id),
          selectionMode: _selectionMode,
          highlight: _highlight == message.id,
          onTap: _selectionMode ? () => _toggleSelection(message) : null,
          onReact: (String emoji) => _state.setReaction(message.id, emoji),
          onForward: () => _forwardMessages(<ChatMessage>[message]),
          onSelect: () => _toggleSelection(message),
          nameFor: (String key) => _state.contactName(key) ?? 'Quelqu\'un',
          photoFor: (String key) => key == 'me'
              ? _state.profile?.photoPath
              : _state.contactPhotoFor(key),
          onEdit: message.editable
              ? () => setState(() {
                  _editing = message;
                  _replyingTo = null;
                  _field.text = message.text;
                  _field.selection = TextSelection.collapsed(
                    offset: message.text.length,
                  );
                  _focus.requestFocus();
                })
              : null,
          onReply: () => setState(() => _replyingTo = message),
          onCopy: () async {
            await Clipboard.setData(ClipboardData(text: message.text));
            if (!mounted) return;
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(const SnackBar(content: Text('Texte copié.')));
          },
          onPin: () => _state.togglePinMessage(message.id),
          onInstallPack: message.fileName?.endsWith('.bluechatstickers') == true
              ? () => _installPack(message)
              : null,
          quotedDeleted:
              message.replyToId != null &&
              (_messages
                      .where(
                        (ChatMessage item) => item.id == message.replyToId,
                      )
                      .firstOrNull
                      ?.deleted ??
                  false),
          onOpenQuoted: message.replyToId == null
              ? null
              : () => _openQuoted(message),
          onDelete: () => _state.deleteForMe(message.id),
          onDeleteForAll: message.outgoing
              ? () => _confirmDeleteForAll(message)
              : null,
        ),
      );
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      children: children,
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: Bc.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.label, required this.onTap});

  final BcIconName icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 20),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        children: <Widget>[
          BcIcon(name: icon, size: 19, color: Bc.white),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }
}

class _EditBar extends StatelessWidget {
  const _EditBar({
    required this.message,
    required this.onCancel,
    required this.onSave,
  });

  final ChatMessage message;
  final VoidCallback onCancel;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: Bc.surface,
        border: Border(left: BorderSide(color: Bc.blue, width: 2)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'MODIFICATION',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w700,
                    color: Bc.blueSoft,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: Bc.muted),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onCancel,
            child: Text(
              'Annuler',
              style: TextStyle(fontSize: 13, color: Bc.muted),
            ),
          ),
          TextButton(
            onPressed: onSave,
            child: const Text('Enregistrer', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

/// Album : grille de 2 ou 3 colonnes, une seule légende.
class _AlbumGroup extends StatelessWidget {
  const _AlbumGroup({required this.messages});

  final List<ChatMessage> messages;

  @override
  Widget build(BuildContext context) {
    final bool out = messages.first.outgoing;
    final String caption = messages
        .map((ChatMessage item) => item.text)
        .firstWhere((String text) => text.isNotEmpty, orElse: () => '');
    final List<String> paths = messages
        .map((ChatMessage item) => item.filePath)
        .whereType<String>()
        .toList();
    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(4),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        decoration: BoxDecoration(
          color: out ? Bc.outgoing : Bc.incoming,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                final int columns = messages.length <= 4 ? 2 : 3;
                final double width =
                    (box.maxWidth - (columns - 1) * 2) / columns;
                return Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: <Widget>[
                    for (int i = 0; i < messages.length; i += 1)
                      GestureDetector(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MediaViewerScreen(
                              paths: paths,
                              initial: i,
                              caption: caption,
                            ),
                          ),
                        ),
                        child: SizedBox(
                          width: width,
                          height: width,
                          child: messages[i].filePath == null
                              ? ColoredBox(color: Bc.surfaceSoft)
                              : Image.file(
                                  File(messages[i].filePath!),
                                  fit: BoxFit.cover,
                                  cacheWidth: 480,
                                ),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                child: Text(
                  caption,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: out ? Bc.outgoingText : Bc.incomingText,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.searching,
    required this.query,
    required this.onOpenContact,
    required this.onClear,
  });

  final bool searching;
  final String query;
  final VoidCallback onOpenContact;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (searching) {
      return BcEmptyState(
        icon: BcIconName.search,
        title: 'Aucun résultat pour « $query »',
        message: 'Essaie un autre mot, ou efface la recherche pour revoir la conversation.',
        actionLabel: 'Effacer la recherche',
        actionIcon: BcIconName.close,
        onAction: onClear,
      );
    }
    return BcEmptyState(
      icon: BcIconName.send,
      title: 'Aucun message',
      message: 'Écris le premier, ou envoie une photo, un fichier ou une note vocale.',
      actionLabel: 'Voir le contact',
      actionIcon: BcIconName.kid,
      onAction: onOpenContact,
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.field,
    required this.focusNode,
    required this.canSend,
    required this.emojiOpen,
    required this.stickerOpen,
    required this.onSend,
    required this.onAttach,
    required this.onEmoji,
    required this.onStickers,
    required this.onTyping,
  });

  final TextEditingController field;
  final FocusNode focusNode;
  final bool canSend;
  final bool emojiOpen;
  final bool stickerOpen;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final VoidCallback onEmoji;
  final VoidCallback onStickers;
  final VoidCallback onTyping;

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(
        14,
        10,
        14,
        bottom > 0 || emojiOpen || stickerOpen ? 8 : 16,
      ),
      decoration: BoxDecoration(
        color: Bc.surface,
        border: Border(top: BorderSide(color: Bc.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              margin: const EdgeInsets.only(right: 10, bottom: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: stickerOpen ? Bc.accentGradient : null,
                color: stickerOpen ? null : Bc.surface,
                border: stickerOpen ? null : Border.all(color: Bc.line),
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (BuildContext sheet) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ListTile(
                          leading: BcIcon(name: BcIconName.attach, color: Bc.blue),
                          title: const Text('Joindre un fichier'),
                          onTap: () {
                            Navigator.of(sheet).pop();
                            onAttach();
                          },
                        ),
                        ListTile(
                          leading: BcIcon(name: BcIconName.mix, color: Bc.blue),
                          title: const Text('Autocollants'),
                          onTap: () {
                            Navigator.of(sheet).pop();
                            onStickers();
                          },
                        ),
                        ListTile(
                          leading: BcIcon(name: BcIconName.smile, color: Bc.blue),
                          title: const Text('Émojis'),
                          onTap: () {
                            Navigator.of(sheet).pop();
                            onEmoji();
                          },
                        ),
                        ListTile(
                          leading: BcIcon(name: BcIconName.mic, color: Bc.blue),
                          title: const Text('Note vocale'),
                          onTap: () {
                            Navigator.of(sheet).pop();
                            onAttach();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                tooltip: 'Plus d\'actions',
                icon: BcIcon(
                  name: stickerOpen ? BcIconName.smile : BcIconName.plus,
                  size: 19,
                  color: stickerOpen ? Colors.white : Bc.blue,
                ),
              ),
            ),
            Expanded(
              child: TextField(
                controller: field,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                onTap: onTyping,
                onChanged: (_) => onTyping(),
                style: TextStyle(fontSize: 13.5, color: Bc.white),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: Bc.surface,
                  hintText: 'Message chiffré',
                  hintStyle: TextStyle(fontSize: 13.5, color: Bc.muted),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(color: Bc.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(color: Bc.line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(color: Bc.blue, width: 1.4),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: Bc.accentGradient,
              ),
              child: TextButton(
                onPressed: canSend ? onSend : null,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.transparent,
                  shape: const CircleBorder(),
                ),
                child: BcIcon(
                  name: BcIconName.send,
                  size: 19,
                  color: canSend
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.6),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
