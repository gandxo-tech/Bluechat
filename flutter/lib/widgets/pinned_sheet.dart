import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../theme/bc_widgets.dart';

/// Feuille des messages épinglés, fond blanc, lignes plates.
Future<void> showPinnedSheet(
  BuildContext context, {
  required List<ChatMessage> pinned,
  required String Function(ChatMessage) authorOf,
  required ValueChanged<ChatMessage> onOpen,
  required ValueChanged<ChatMessage> onUnpin,
  required Future<void> Function() onUnpinAll,
}) {
  final List<ChatMessage> list = pinned
      .where((ChatMessage item) => item.pinned && !item.deleted)
      .toList()
    ..sort((ChatMessage a, ChatMessage b) => b.at.compareTo(a.at));
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFFFFFFFF),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (BuildContext sheet) => StatefulBuilder(
      builder: (BuildContext context, StateSetter setModal) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${list.length} épinglé${list.length > 1 ? 's' : ''}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF16213A),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheet).pop(),
                        tooltip: 'Fermer',
                        icon: BcIcon(
                          name: BcIconName.close,
                          size: 18,
                          color: Color(0xFF6B7A90),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE3EAF5)),
                Flexible(
                  child: list.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(22),
                          child: Text(
                            'Aucun message épinglé.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B7A90),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: list.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            color: Color(0xFFE3EAF5),
                          ),
                          itemBuilder: (BuildContext context, int index) {
                            final ChatMessage message = list[index];
                            return InkWell(
                              onTap: () {
                                Navigator.of(sheet).pop();
                                onOpen(message);
                              },
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  10,
                                  6,
                                  10,
                                ),
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            '${authorOf(message)} · '
                                            '${message.at.day}/${message.at.month} '
                                            '${BcFormat.time(message.at)}',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF2E6BFF),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            message.text.isEmpty
                                                ? 'Pièce jointe'
                                                : message.text,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: Color(0xFF16213A),
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        onUnpin(message);
                                        setModal(() => list.remove(message));
                                      },
                                      child: const Text(
                                        'Détacher',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF2E6BFF),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const Divider(height: 1, color: Color(0xFFE3EAF5)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: TextButton(
                    onPressed: list.isEmpty
                        ? null
                        : () async {
                            await onUnpinAll();
                            if (context.mounted) {
                              Navigator.of(sheet).pop();
                            }
                          },
                    child: const Text(
                      'Tout détacher',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF2E6BFF),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
