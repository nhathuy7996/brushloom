import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/stroke_renderer.dart';
import '../models/brush.dart';
import '../models/stroke.dart';
import '../state/document.dart';
import 'common.dart';

/// Brush library + stabilization (or fill threshold when the fill tool is on).
class BrushPanel extends StatelessWidget {
  const BrushPanel({super.key, required this.doc});

  final DrawingDocument doc;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: doc,
      builder: (context, _) {
        if (doc.tool == Tool.fill) return _fillPanel();
        final current = doc.settings.brush;
        return PanelCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PanelTitle(doc.tool == Tool.eraser ? 'Tẩy — kiểu đầu tẩy' : 'Thư viện bút'),
              for (final type in BrushType.values)
                _BrushTile(
                  type: type,
                  selected: type == current,
                  onTap: () => doc.setBrushType(type),
                ),
              const Divider(height: 24),
              Text('Ổn định nét (StreamLine): ${(doc.stabilization * 100).round()}%'),
              Slider(value: doc.stabilization, onChanged: doc.setStabilization),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Vẽ bằng ngón tay'),
                subtitle: const Text('Tắt khi dùng Apple Pencil để chống chạm lòng bàn tay'),
                value: doc.fingerDrawing,
                onChanged: doc.setFingerDrawing,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _fillPanel() {
    return PanelCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const PanelTitle('Đổ màu'),
          const Text(
            'Chạm vào vùng kín để đổ màu vào lớp đang chọn. '
            'Vùng được xác định theo tất cả các lớp đang hiển thị.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Text('Ngưỡng màu: ${(doc.fillTolerance * 100).round()}%'),
          Slider(value: doc.fillTolerance, onChanged: doc.setFillTolerance),
        ],
      ),
    );
  }
}

class _BrushTile extends StatelessWidget {
  const _BrushTile({required this.type, required this.selected, required this.onTap});

  final BrushType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? kAccent.withValues(alpha: 0.18) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: <Widget>[
              Icon(type.icon, size: 20, color: selected ? kAccent : Colors.white70),
              const SizedBox(width: 10),
              SizedBox(width: 90, child: Text(type.label)),
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: CustomPaint(painter: _BrushPreviewPainter(type)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrushPreviewPainter extends CustomPainter {
  _BrushPreviewPainter(this.type);

  final BrushType type;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Stroke(
      brush: type,
      color: Colors.white,
      size: math.min(size.height * 0.32, 11),
      opacity: 1,
      erase: false,
      seed: 7,
    );
    const n = 60;
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      stroke.add(StrokePoint(
        Offset(6 + t * (size.width - 12), size.height / 2 + math.sin(t * math.pi * 2) * size.height * 0.22),
        0.15 + 0.85 * math.sin(t * math.pi),
      ));
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    StrokeRenderer.draw(canvas, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BrushPreviewPainter old) => old.type != type;
}
