import 'dart:io';

import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_widgets.dart';
import 'chat_screen.dart';
import 'media_viewer_screen.dart';
import 'room_screen.dart';
import '../widgets/bc_states.dart';

/// Médias, documents et liens d'une conversation. Lecture locale seulement.
class MediaScreen extends StatefulWidget {
  const MediaScreen({
    required this.state,
    this.contactId,
    this.roomId,
    super.key,
  });

  final AppState state;
  final String? contactId;
  final String? roomId;

  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen>
    with SingleTickerProviderStateMixin {
  static const Color _ink = Color(0xFF16213A);
  static const Color _quiet = Color(0xFF6B7A90);
  static const Color _blue = Color(0xFF2E6BFF);
  static const Color _line = Color(0xFFE3EAF5);

  late final TabController _tabs = TabController(length: 3, vsync: this);

  List<ChatMessage> get _all => widget.state
      .messagesFor(contactId: widget.contactId, roomId: widget.roomId)
      .where((ChatMessage item) => !item.deleted)
      .toList()
    ..sort((ChatMessage a, ChatMessage b) => b.at.compareTo(a.at));

  List<ChatMessage> get _photos => _all
      .where(
        (ChatMessage item) =>
            item.kind == MessageKind.photo && item.filePath != null,
      )
      .toList();

  List<ChatMessage> get _docs =>
      _all.where((ChatMessage item) => item.kind == MessageKind.file).toList();

  List<({ChatMessage message, String url})> get _links {
    final RegExp url = RegExp(
      r'''https?://[^\s<>"']+|www\.[^\s<>"']+''',
      caseSensitive: false,
    );
    final List<({ChatMessage message, String url})> list =
        <({ChatMessage message, String url})>[];
    for (final ChatMessage message in _all) {
      for (final RegExpMatch match in url.allMatches(message.text)) {
        list.add((message: message, url: match.group(0)!));
      }
    }
    return list;
  }

  void _openMessage(ChatMessage message) {
    Navigator.of(context).pop();
    if (message.roomId != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RoomScreen(
            state: widget.state,
            roomId: message.roomId!,
            focusMessageId: message.id,
          ),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            state: widget.state,
            contactId: message.contactId!,
            focusMessageId: message.id,
          ),
        ),
      );
    }
  }

  void _openPhoto(ChatMessage message) {
    final List<ChatMessage> photos = _photos;
    final List<String> paths = photos
        .map((ChatMessage item) => item.filePath!)
        .where((String path) => File(path).existsSync())
        .toList();
    if (paths.isEmpty) return;
    final int index = paths.indexOf(message.filePath!);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MediaViewerScreen(
          paths: paths,
          initial: index < 0 ? 0 : index,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<ChatMessage> photos = _photos;
    final List<ChatMessage> docs = _docs;
    final List<({ChatMessage message, String url})> links = _links;
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFFFF),
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Retour',
          icon: BcIcon(name: BcIconName.back, size: 20, color: _quiet),
        ),
        title: const Text(
          'Médias, liens et docs',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          TabBar(
            controller: _tabs,
            labelColor: _blue,
            unselectedLabelColor: _quiet,
            indicatorColor: _blue,
            labelStyle: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
            tabs: const <Widget>[
              Tab(text: 'Photos'),
              Tab(text: 'Documents'),
              Tab(text: 'Liens'),
            ],
          ),
          const Divider(height: 1, color: _line),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: <Widget>[
                photos.isEmpty
                    ? _empty(context, 'Aucune photo pour l\'instant.')
                    : GridView.builder(
                        padding: const EdgeInsets.all(1),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 1,
                              crossAxisSpacing: 1,
                            ),
                        itemCount: photos.length,
                        itemBuilder: (BuildContext context, int index) {
                          final ChatMessage message = photos[index];
                          final File file = File(message.filePath!);
                          return InkWell(
                            onTap: () => _openPhoto(message),
                            child: file.existsSync()
                                ? Image.file(file, fit: BoxFit.cover)
                                 : ColoredBox(
                                    color: Color(0xFFE7EEFA),
                                    child: Center(
                                      child: BcIcon(
                                        name: BcIconName.gallery,
                                        size: 18,
                                        color: _quiet,
                                      ),
                                    ),
                                  ),
                          );
                        },
                      ),
                docs.isEmpty
                    ? _empty(context, 'Aucun document pour l\'instant.')
                    : ListView.separated(
                        itemCount: docs.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: _line),
                        itemBuilder: (BuildContext context, int index) {
                          final ChatMessage message = docs[index];
                          return ListTile(
                            leading: BcIcon(
                              name: BcIconName.file,
                              size: 20,
                              color: _blue,
                            ),
                            title: Text(
                              message.fileName ?? 'Fichier',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _ink,
                              ),
                            ),
                            subtitle: Text(
                              '${BcFormat.size(message.fileSize)} · '
                              '${message.at.day}/${message.at.month}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: _quiet,
                              ),
                            ),
                            onTap: () => _openMessage(message),
                          );
                        },
                      ),
                links.isEmpty
                    ? _empty(context, 'Aucun lien pour l\'instant.')
                    : ListView.separated(
                        itemCount: links.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: _line),
                        itemBuilder: (BuildContext context, int index) {
                          final ({ChatMessage message, String url}) row =
                              links[index];
                          return ListTile(
                            leading: BcIcon(
                              name: BcIconName.doc,
                              size: 19,
                              color: _blue,
                            ),
                            title: Text(
                              row.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _blue,
                              ),
                            ),
                            subtitle: Text(
                              '${row.message.at.day}/${row.message.at.month}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: _quiet,
                              ),
                            ),
                            onTap: () => _openMessage(row.message),
                          );
                        },
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context, String text) => BcEmptyState(
    icon: BcIconName.attach,
    title: 'Aucune pièce jointe',
    message: '$text Envoie une photo, un fichier ou un lien dans la conversation.',
    actionLabel: 'Revenir à la conversation',
    actionIcon: BcIconName.back,
    onAction: () => Navigator.of(context).pop(),
  );
}
