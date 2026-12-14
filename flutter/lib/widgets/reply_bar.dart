import 'package:flutter/material.dart';

import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Barre posée au-dessus du champ : qui l'on cite, et le début du message.
class BcReplyBar extends StatelessWidget {
  const BcReplyBar({
    required this.name,
    required this.text,
    required this.onClose,
    super.key,
  });

  final String name;
  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: Bc.blue, width: 2)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Bc.blueSoft,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Bc.muted),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: 'Annuler la réponse',
            icon: BcIcon(name: BcIconName.close, size: 16, color: Bc.muted),
          ),
        ],
      ),
    );
  }
}
