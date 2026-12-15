import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/bc_widgets.dart';

/// Visionneuse plein écran, glissement d'une photo à l'autre.
class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({
    required this.paths,
    this.initial = 0,
    this.caption = '',
    super.key,
  });

  final List<String> paths;
  final int initial;
  final String caption;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  late final PageController _controller = PageController(
    initialPage: widget.initial,
  );
  late int _index = widget.initial;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFFFF),
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Fermer',
          icon: BcIcon(
            name: BcIconName.close,
            size: 20,
            color: Color(0xFF16213A),
          ),
        ),
        title: Text(
          '${_index + 1} / ${widget.paths.length}',
          style: const TextStyle(
            fontSize: 14,
            color: Color(0xFF16213A),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.paths.length,
              onPageChanged: (int value) => setState(() => _index = value),
              itemBuilder: (BuildContext context, int index) {
                final File file = File(widget.paths[index]);
                if (!file.existsSync()) {
                  return const Center(
                    child: Text(
                      'Photo absente',
                      style: TextStyle(color: Color(0xFF6B7A90)),
                    ),
                  );
                }
                return InteractiveViewer(
                  maxScale: 4,
                  child: Center(child: Image.file(file)),
                );
              },
            ),
          ),
          if (widget.caption.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFE3EAF5))),
              ),
              child: Text(
                widget.caption,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF16213A),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
