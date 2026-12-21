import 'package:flutter/material.dart';

import '../state/document.dart';
import 'common.dart';
import '../l10n/l10n.dart';

const List<Color> _palette = <Color>[
  Color(0xFF000000), Color(0xFF424242), Color(0xFF9E9E9E), Color(0xFFFFFFFF),
  Color(0xFFE53935), Color(0xFFFB8C00), Color(0xFFFDD835), Color(0xFF7CB342),
  Color(0xFF43A047), Color(0xFF00897B), Color(0xFF00ACC1), Color(0xFF1E88E5),
  Color(0xFF3949AB), Color(0xFF8E24AA), Color(0xFFD81B60), Color(0xFFF48FB1),
  Color(0xFF6D4C41), Color(0xFFA1887F), Color(0xFFFFCC99), Color(0xFFFFF3E0),
];

class ColorPanel extends StatelessWidget {
  const ColorPanel({super.key, required this.doc});

  final DrawingDocument doc;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: doc,
      builder: (context, _) {
        return PanelCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PanelTitle(context.l10n.colorTitle),
              ColorPicker(color: doc.color, onChanged: doc.setColor),
              if (doc.recentColors.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(context.l10n.recentColors, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 6),
                _Swatches(colors: doc.recentColors, selected: doc.color, onTap: doc.setColor),
              ],
              const SizedBox(height: 12),
              Text(context.l10n.palette, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 6),
              _Swatches(colors: _palette, selected: doc.color, onTap: doc.setColor),
            ],
          ),
        );
      },
    );
  }
}

class _Swatches extends StatelessWidget {
  const _Swatches({required this.colors, required this.selected, required this.onTap});

  final List<Color> colors;
  final Color selected;
  final ValueChanged<Color> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final c in colors)
          GestureDetector(
            onTap: () => onTap(c),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: c.toARGB32() == selected.toARGB32() ? kAccent : Colors.white24,
                  width: c.toARGB32() == selected.toARGB32() ? 3 : 1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// HSV picker: saturation/value square + hue bar.
class ColorPicker extends StatefulWidget {
  const ColorPicker({super.key, required this.color, required this.onChanged});

  final Color color;
  final ValueChanged<Color> onChanged;

  @override
  State<ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<ColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.color);

  @override
  void didUpdateWidget(covariant ColorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only resync from outside changes, so hue is kept for greys we produced.
    if (widget.color.toARGB32() != _hsv.toColor().toARGB32()) {
      _hsv = HSVColor.fromColor(widget.color);
    }
  }

  void _set(HSVColor c) {
    setState(() => _hsv = c);
    widget.onChanged(c.toColor());
  }

  void _onSv(Offset p, Size size) {
    final s = (p.dx / size.width).clamp(0.0, 1.0).toDouble();
    final v = (1 - p.dy / size.height).clamp(0.0, 1.0).toDouble();
    _set(_hsv.withSaturation(s).withValue(v));
  }

  void _onHue(Offset p, Size size) {
    final h = (p.dx / size.width).clamp(0.0, 1.0).toDouble() * 360;
    _set(_hsv.withHue(h.clamp(0.0, 359.9).toDouble()));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final svSize = Size(w, 180);
        final hueSize = Size(w, 24);
        final hex = _hsv.toColor().toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            GestureDetector(
              onPanDown: (d) => _onSv(d.localPosition, svSize),
              onPanUpdate: (d) => _onSv(d.localPosition, svSize),
              child: CustomPaint(size: svSize, painter: _SvPainter(_hsv)),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onPanDown: (d) => _onHue(d.localPosition, hueSize),
              onPanUpdate: (d) => _onHue(d.localPosition, hueSize),
              child: CustomPaint(size: hueSize, painter: _HuePainter(_hsv.hue)),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 24,
                  decoration: BoxDecoration(
                    color: _hsv.toColor(),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.white24),
                  ),
                ),
                const SizedBox(width: 10),
                Text('#$hex', style: const TextStyle(fontFamily: 'monospace')),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SvPainter extends CustomPainter {
  _SvPainter(this.hsv);

  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)));
    canvas.drawRect(rect, Paint()..color = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor());
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: <Color>[Colors.white, Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Colors.black.withValues(alpha: 0), Colors.black],
        ).createShader(rect),
    );
    canvas.restore();
    final p = Offset(hsv.saturation * size.width, (1 - hsv.value) * size.height);
    canvas.drawCircle(p, 9, Paint()..color = hsv.toColor());
    canvas.drawCircle(p, 9, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.drawCircle(p, 10.5, Paint()..color = Colors.black45..style = PaintingStyle.stroke..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant _SvPainter old) => old.hsv != hsv;
}

class _HuePainter extends CustomPainter {
  _HuePainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)),
      Paint()
        ..shader = LinearGradient(
          colors: <Color>[
            for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble() % 360, 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    final x = hue / 360 * size.width;
    final thumb = Rect.fromCenter(center: Offset(x, size.height / 2), width: 8, height: size.height + 4);
    final rr = RRect.fromRectAndRadius(thumb, const Radius.circular(4));
    canvas.drawRRect(rr, Paint()..color = Colors.white);
    canvas.drawRRect(rr, Paint()..color = Colors.black45..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _HuePainter old) => old.hue != hue;
}
