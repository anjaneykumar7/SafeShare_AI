import 'dart:typed_data';

import 'package:detection_engine/detection_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// A box drawn over a page.
class CanvasBox {
  const CanvasBox({
    required this.id,
    required this.rect,
    required this.selected,
    this.manual = false,
    this.focused = false,
  });

  final String id;
  final TextBox rect;
  final bool selected;
  final bool manual;
  final bool focused;
}

enum CanvasMode {
  /// Translucent highlights; tap toggles.
  review,

  /// Opaque preview of what will be burned in.
  preview,
}

/// Displays a page image with redaction boxes mapped from page-pixel
/// coordinates. Optionally lets the user draw new boxes.
class PageCanvas extends StatefulWidget {
  const PageCanvas({
    super.key,
    required this.png,
    required this.pageWidth,
    required this.pageHeight,
    this.boxes = const [],
    this.mode = CanvasMode.review,
    this.whiteout = false,
    this.onTapBox,
    this.drawEnabled = false,
    this.onDraw,
  });

  final Uint8List png;
  final int pageWidth;
  final int pageHeight;
  final List<CanvasBox> boxes;
  final CanvasMode mode;
  final bool whiteout;
  final ValueChanged<String>? onTapBox;
  final bool drawEnabled;
  final ValueChanged<TextBox>? onDraw;

  @override
  State<PageCanvas> createState() => _PageCanvasState();
}

class _PageCanvasState extends State<PageCanvas> {
  Offset? _dragStart;
  Offset? _dragNow;

  @override
  Widget build(BuildContext context) {
    final aspect = widget.pageWidth / widget.pageHeight;
    return AspectRatio(
      aspectRatio: aspect,
      child: LayoutBuilder(builder: (context, c) {
        final scale = c.maxWidth / widget.pageWidth;
        Rect toView(TextBox b) => Rect.fromLTRB(b.left * scale, b.top * scale, b.right * scale, b.bottom * scale);

        final overlay = <Widget>[];
        for (final b in widget.boxes) {
          final r = toView(b.rect);
          final opaque = widget.mode == CanvasMode.preview && b.selected;
          final color = b.manual ? AppColors.info : AppColors.primary;
          overlay.add(Positioned.fromRect(
            rect: r,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.drawEnabled || widget.onTapBox == null ? null : () => widget.onTapBox!(b.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  color: opaque
                      ? (widget.whiteout ? Colors.white : Colors.black)
                      : b.selected
                          ? color.withValues(alpha: 0.28)
                          : Colors.transparent,
                  border: opaque
                      ? null
                      : Border.all(
                          color: b.selected ? color : AppColors.warning,
                          width: b.focused ? 3 : 1.6,
                        ),
                  borderRadius: BorderRadius.circular(opaque ? 1 : 3),
                ),
              ),
            ),
          ));
        }
        if (_dragStart != null && _dragNow != null) {
          overlay.add(Positioned.fromRect(
            rect: Rect.fromPoints(_dragStart!, _dragNow!),
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.2),
                  border: Border.all(color: AppColors.info, width: 2),
                ),
              ),
            ),
          ));
        }

        Widget content = Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(widget.png, fit: BoxFit.fill, gaplessPlayback: true, filterQuality: FilterQuality.medium),
            ...overlay,
          ],
        );
        if (widget.drawEnabled) {
          content = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => setState(() {
              _dragStart = d.localPosition;
              _dragNow = d.localPosition;
            }),
            onPanUpdate: (d) => setState(() => _dragNow = Offset(
                  d.localPosition.dx.clamp(0, c.maxWidth),
                  d.localPosition.dy.clamp(0, c.maxHeight),
                )),
            onPanEnd: (_) {
              final s = _dragStart;
              final e = _dragNow;
              setState(() {
                _dragStart = null;
                _dragNow = null;
              });
              if (s == null || e == null) return;
              final r = Rect.fromPoints(s, e);
              if (r.width < 6 || r.height < 6) return;
              widget.onDraw?.call(TextBox(r.left / scale, r.top / scale, r.right / scale, r.bottom / scale));
            },
            child: content,
          );
        }
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: context.palette.border),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12)],
          ),
          child: ClipRect(child: content),
        );
      }),
    );
  }
}

/// Shows text with sensitive spans highlighted (text documents).
class HighlightedText extends StatelessWidget {
  const HighlightedText({
    super.key,
    required this.text,
    required this.spans,
    this.onTapSpan,
    this.maxLines,
    this.style,
  });

  final String text;

  /// (start, end, id, selected, manual)
  final List<(int, int, String, bool, bool)> spans;
  final ValueChanged<String>? onTapSpan;
  final int? maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? context.text.bodyMedium?.copyWith(fontFamily: 'monospace', fontSize: 13, height: 1.5);
    final sorted = [...spans]..sort((a, b) => a.$1.compareTo(b.$1));
    final children = <InlineSpan>[];
    var cursor = 0;
    for (final s in sorted) {
      if (s.$1 < cursor) continue;
      if (s.$1 > cursor) children.add(TextSpan(text: text.substring(cursor, s.$1)));
      final color = s.$5 ? AppColors.info : AppColors.primary;
      children.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(
          onTap: onTapSpan == null ? null : () => onTapSpan!(s.$3),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: s.$4 ? (context.isDark ? Colors.black : AppColors.navy) : color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: s.$4 ? Colors.transparent : AppColors.warning),
            ),
            child: Text(
              text.substring(s.$1, s.$2),
              style: base?.copyWith(color: s.$4 ? Colors.transparent : null),
            ),
          ),
        ),
      ));
      cursor = s.$2;
    }
    if (cursor < text.length) children.add(TextSpan(text: text.substring(cursor)));
    return Text.rich(
      TextSpan(style: base, children: children),
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.clip : TextOverflow.fade,
    );
  }
}
