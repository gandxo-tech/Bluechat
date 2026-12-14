import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'bc_avatar.dart';

/// Choisit où transférer. Renvoie « contact:<id> » ou « room:<id> ».
Future<List<String>?> pickTransferTargets(
  BuildContext context,
  AppState state,
) async {
  final Set<String> picked = <String>{};
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (BuildContext sheet) => StatefulBuilder(
      builder: (BuildContext context, StateSetter setModal) {
        final List<Room> rooms = state.activeRooms;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Transférer vers',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Bc.white,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(sheet).pop(),
                        child: Text(
                          'Annuler',
                          style: TextStyle(fontSize: 12.5, color: Bc.muted),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    children: <Widget>[
                      if (rooms.isNotEmpty) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                          child: Text(
                            'SALONS',
                            style: TextStyle(
                              fontSize: 10.5,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w700,
                              color: Bc.muted,
                            ),
                          ),
                        ),
                        for (final Room room in rooms)
                          _TargetRow(
                            label: room.name,
                            online: room.members.isNotEmpty &&
                                state.mesh.endpointForContact(
                                      room.members.first,
                                    ) !=
                                    null,
                            checked: picked.contains('room:${room.id}'),
                            onTap: () => setModal(() {
                              final String key = 'room:${room.id}';
                              if (!picked.remove(key)) picked.add(key);
                            }),
                          ),
                      ],
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                        child: Text(
                          'CONTACTS',
                          style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 1.6,
                            fontWeight: FontWeight.w700,
                            color: Bc.muted,
                          ),
                        ),
                      ),
                      for (final NearbyContact contact
                          in state.contacts.values)
                        _TargetRow(
                          label: state.contactName(contact.id) ?? contact.name,
                          online:
                              state.mesh.endpointForContact(contact.id) != null,
                          checked: picked.contains('contact:${contact.id}'),
                          onTap: () => setModal(() {
                            final String key = 'contact:${contact.id}';
                            if (!picked.remove(key)) picked.add(key);
                          }),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                  child: BcBar(
                    label: picked.isEmpty
                        ? 'Transférer'
                        : 'Transférer à ${picked.length}',
                    icon: BcIconName.send,
                    onPressed: picked.isEmpty
                        ? null
                        : () => Navigator.of(sheet).pop(picked.toList()),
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

class _TargetRow extends StatelessWidget {
  const _TargetRow({
    required this.label,
    required this.online,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool online;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: <Widget>[
            BcAvatar(pseudo: label, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
            BcPastille(size: 5, color: online ? Bc.blue : Bc.muted),
            const SizedBox(width: 10),
            BcIcon(
              name: checked ? BcIconName.radioOn : BcIconName.radioOff,
              size: 17,
              color: checked ? Bc.blueSoft : Bc.muted,
            ),
          ],
        ),
      ),
    );
  }
}
