import 'package:flutter/material.dart';

import '../data/emojis.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Clavier d'émojis local : recherche, récents, catégories, tons de peau,
/// insertion au curseur et mix de deux émojis en autocollant.
class EmojiPicker extends StatefulWidget {
  const EmojiPicker({
    required this.onEmoji,
    required this.onSticker,
    required this.onClose,
    super.key,
    this.recents = const <String>[],
    this.height = 292,
  });

  final ValueChanged<String> onEmoji;
  final Future<void> Function(String first, String second) onSticker;
  final VoidCallback onClose;
  final List<String> recents;
  final double height;

  @override
  State<EmojiPicker> createState() => EmojiPickerState();
}

class EmojiPickerState extends State<EmojiPicker> {
  final TextEditingController _search = TextEditingController();

  BcEmojiCategory _category = BcEmojiCategory.smileys;
  int _tone = 0;
  bool _searching = false;
  bool _mix = false;
  String? _mixFirst;
  String? _mixSecond;
  bool _sending = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _insert(BcEmoji emoji) {
    if (_mix) {
      setState(() {
        if (_mixFirst == null) {
          _mixFirst = emoji.char;
        } else if (_mixSecond == null) {
          _mixSecond = emoji.char;
        } else {
          _mixFirst = _mixSecond;
          _mixSecond = emoji.char;
        }
      });
      return;
    }
    widget.onEmoji(emoji.withSkin(_tone));
  }

  Future<void> _sendSticker() async {
    final String? a = _mixFirst;
    final String? b = _mixSecond;
    if (a == null || b == null || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSticker(a, b);
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _mixFirst = null;
          _mixSecond = null;
        });
      }
    }
  }

  List<BcEmoji> get _list {
    if (_searching && _search.text.trim().isNotEmpty) {
      return searchEmojis(_search.text);
    }
    if (_mix) return allEmojis;
    return emojiCatalog[_category] ?? <BcEmoji>[];
  }

  static BcIconName _iconFor(BcEmojiCategory category) => switch (category) {
    BcEmojiCategory.smileys => BcIconName.smile,
    BcEmojiCategory.people => BcIconName.users,
    BcEmojiCategory.animals => BcIconName.paw,
    BcEmojiCategory.food => BcIconName.cup,
    BcEmojiCategory.activity => BcIconName.ball,
    BcEmojiCategory.travel => BcIconName.car,
    BcEmojiCategory.objects => BcIconName.bulb,
    BcEmojiCategory.symbols => BcIconName.hash,
  };

  Widget _tab({
    required bool active,
    required BcIconName icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? Bc.blue.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: BcIcon(
            name: icon,
            size: 18,
            color: active ? Bc.blueSoft : Bc.muted,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<BcEmoji> list = _list;
    final bool showRecents =
        !_mix && !_searching && _category == BcEmojiCategory.smileys;

    return SizedBox(
      height: widget.height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Bc.surface,
          border: Border(top: BorderSide(color: Bc.line)),
        ),
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 2),
              child: Row(
                children: <Widget>[
                  if (_searching)
                    Expanded(
                      child: TextField(
                        controller: _search,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 13.5),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Chercher un émoji',
                          prefixIcon: BcIcon(
                            name: BcIconName.search,
                            size: 17,
                            color: Bc.muted,
                          ),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () => setState(_search.clear),
                                  tooltip: 'Effacer la recherche',
                                  icon: BcIcon(
                                    name: BcIconName.close,
                                    size: 15,
                                    color: Bc.muted,
                                  ),
                                ),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            _tab(
                              active:
                                  !_mix && _category == BcEmojiCategory.smileys,
                              icon: BcIconName.clock,
                              label: 'Récents',
                              onTap: () => setState(() {
                                _mix = false;
                                _searching = false;
                                _category = BcEmojiCategory.smileys;
                              }),
                            ),
                            for (final BcEmojiCategory category
                                in BcEmojiCategory.values)
                              _tab(
                                active: !_mix && _category == category,
                                icon: _iconFor(category),
                                label: category.label,
                                onTap: () => setState(() {
                                  _mix = false;
                                  _searching = false;
                                  _category = category;
                                }),
                              ),
                            _tab(
                              active: _mix,
                              icon: BcIconName.mix,
                              label: 'Mix de deux émojis',
                              onTap: () => setState(() {
                                _mix = true;
                                _searching = false;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ),
                  IconButton(
                    onPressed: () {
                      if (_searching) {
                        setState(() {
                          _searching = false;
                          _search.clear();
                        });
                      } else {
                        setState(() => _searching = true);
                      }
                    },
                    tooltip: 'Chercher',
                    icon: BcIcon(
                      name: BcIconName.search,
                      size: 18,
                      color: Bc.muted,
                    ),
                  ),
                  IconButton(
                    onPressed: widget.onClose,
                    tooltip: 'Fermer les émojis',
                    icon: BcIcon(
                      name: BcIconName.close,
                      size: 18,
                      color: Bc.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (_mix)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                child: Row(
                  children: <Widget>[
                    _Slot(char: _mixFirst),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: BcIcon(
                        name: BcIconName.plus,
                        size: 16,
                        color: Bc.muted,
                      ),
                    ),
                    _Slot(char: _mixSecond),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _mixFirst == null
                            ? 'Choisis un premier émoji.'
                            : _mixSecond == null
                            ? 'Choisis un second émoji.'
                            : 'Ton autocollant est prêt.',
                        style: TextStyle(fontSize: 11.5, color: Bc.muted),
                      ),
                    ),
                    TextButton(
                      onPressed: _sending ? null : _sendSticker,
                      child: Text(
                        _sending ? '...' : 'Envoyer',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _mixSecond == null ? Bc.muted : Bc.blueSoft,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (_category == BcEmojiCategory.people && !_searching)
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: <Widget>[
                    for (final BcSkinTone tone in skinTones)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: GestureDetector(
                          onTap: () => setState(() => _tone = tone.value),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _tone == tone.value
                                  ? Bc.blue.withValues(alpha: 0.2)
                                  : Bc.surfaceSoft,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _tone == tone.value ? Bc.blue : Bc.line,
                              ),
                            ),
                            child: Text(
                              tone.label,
                              style: TextStyle(
                                fontSize: 11,
                                color: _tone == tone.value
                                    ? Bc.blueSoft
                                    : Bc.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (showRecents && widget.recents.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: <Widget>[
                    Center(
                      child: Text(
                        'Récents',
                        style: TextStyle(fontSize: 10.5, color: Bc.muted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final String char in widget.recents.take(12))
                      _EmojiButton(
                        char: char,
                        onTap: () => widget.onEmoji(char),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text(
                        'Aucun émoji pour ces mots.',
                        style: TextStyle(fontSize: 12.5, color: Bc.muted),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 46,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                          ),
                      itemCount: list.length,
                      itemBuilder: (BuildContext context, int index) {
                        final BcEmoji emoji = list[index];
                        final String char = emoji.withSkin(
                          _category == BcEmojiCategory.people ? _tone : 0,
                        );
                        return _EmojiButton(
                          char: char,
                          onTap: () => _insert(
                            _category == BcEmojiCategory.people
                                ? emoji
                                : BcEmoji(emoji.char, emoji.keywords),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmojiButton extends StatelessWidget {
  const _EmojiButton({required this.char, required this.onTap});

  final String char;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Center(child: Text(char, style: const TextStyle(fontSize: 25))),
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({required this.char});

  final String? char;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Bc.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: char == null ? Bc.line : Bc.blue),
      ),
      child: Text(char ?? '', style: const TextStyle(fontSize: 22)),
    );
  }
}
