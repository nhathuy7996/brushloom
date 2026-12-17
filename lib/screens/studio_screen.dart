import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/brush.dart';
import '../services/exporter.dart';
import '../state/document.dart';
import '../state/view_transform.dart';
import '../timelapse/timelapse_screen.dart';
import '../widgets/brush_panel.dart';
import '../widgets/color_panel.dart';
import '../widgets/common.dart';
import '../widgets/drawing_canvas.dart';
import '../widgets/layers_panel.dart';
import '../widgets/side_bar.dart';

enum _Panel { none, brush, layers, color }

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final DrawingDocument doc = DrawingDocument();
  final ViewTransform view = ViewTransform();
  _Panel _panel = _Panel.none;
  StreamSubscription<String>? _messages;

  @override
  void initState() {
    super.initState();
    _messages = doc.messages.listen((m) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(m),
          duration: const Duration(milliseconds: 1200),
          behavior: SnackBarBehavior.floating,
          width: 360,
        ));
    });
  }

  @override
  void dispose() {
    _messages?.cancel();
    doc.dispose();
    view.dispose();
    super.dispose();
  }

  void _toggle(_Panel p) => setState(() => _panel = _panel == p ? _Panel.none : p);

  /// Tapping the active tool again opens its settings (like Procreate).
  void _selectTool(Tool t) {
    if (doc.tool == t) {
      _toggle(_Panel.brush);
    } else {
      doc.setTool(t);
    }
  }

  Future<void> _confirmNewCanvas() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Canvas mới?'),
        content: const Text('Toàn bộ nét vẽ và lịch sử hiện tại sẽ bị xoá.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Tạo mới')),
        ],
      ),
    );
    if (ok == true) {
      doc.newCanvas();
      view.fit(doc.size);
    }
  }

  bool _exporting = false;

  Future<void> _export({required bool transparent}) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await doc.exportPng(transparent: transparent);
      if (bytes == null || !mounted) return;
      final size = MediaQuery.sizeOf(context);
      await sharePng(bytes, origin: Rect.fromLTWH(0, 0, size.width / 3, 60));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không xuất được ảnh: $e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _openTimelapse() {
    doc.cancelStroke();
    setState(() => _panel = _Panel.none);
    Navigator.of(context).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => TimelapseScreen(doc: doc)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): doc.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): doc.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true): doc.redo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true): doc.redo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): doc.redo,
        const SingleActivator(LogicalKeyboardKey.keyB): () => doc.setTool(Tool.brush),
        const SingleActivator(LogicalKeyboardKey.keyE): () => doc.setTool(Tool.eraser),
        const SingleActivator(LogicalKeyboardKey.keyG): () => doc.setTool(Tool.fill),
        const SingleActivator(LogicalKeyboardKey.keyI): () => doc.setTool(Tool.eyedropper),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF2B2B2E),
          body: Stack(
            children: <Widget>[
              Positioned.fill(child: DrawingCanvas(document: doc, view: view)),
              if (_panel != _Panel.none)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _panel = _Panel.none),
                  ),
                ),
              Positioned(top: 0, left: 0, right: 0, child: _topBar()),
              Positioned(
                left: 10,
                top: 0,
                bottom: 0,
                child: Center(child: SideBar(doc: doc)),
              ),
              if (_panel != _Panel.none)
                Positioned(
                  top: top + 60,
                  right: 12,
                  child: switch (_panel) {
                    _Panel.brush => BrushPanel(doc: doc),
                    _Panel.color => ColorPanel(doc: doc),
                    _Panel.layers => LayersPanel(doc: doc),
                    _Panel.none => const SizedBox.shrink(),
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return ListenableBuilder(
      listenable: doc,
      builder: (context, _) {
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xE6151517), Color(0x00151517)],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 56,
              child: Row(
                children: <Widget>[
                  const SizedBox(width: 6),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.menu),
                    onSelected: (v) {
                      switch (v) {
                        case 'new':
                          _confirmNewCanvas();
                        case 'fit':
                          view.fit(doc.size);
                        case 'png':
                          _export(transparent: false);
                        case 'png-alpha':
                          _export(transparent: true);
                        case 'timelapse':
                          _openTimelapse();
                      }
                    },
                    itemBuilder: (context) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(value: 'png', child: Text('Xuất PNG')),
                      PopupMenuItem<String>(value: 'png-alpha', child: Text('Xuất PNG (nền trong suốt)')),
                      PopupMenuItem<String>(value: 'timelapse', child: Text('Time-lapse (xem / xuất video)')),
                      PopupMenuDivider(),
                      PopupMenuItem<String>(value: 'new', child: Text('Canvas mới')),
                      PopupMenuItem<String>(value: 'fit', child: Text('Vừa màn hình')),
                    ],
                  ),
                  const Text('Brushloom', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  IconButton(
                    tooltip: 'Vừa màn hình',
                    icon: const Icon(Icons.fit_screen),
                    onPressed: () => view.fit(doc.size),
                  ),
                  const Spacer(),
                  if (doc.fillBusy || _exporting)
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  _BarButton(
                    icon: Icons.brush,
                    tooltip: 'Bút (chạm lần nữa để chọn loại bút)',
                    active: doc.tool == Tool.brush,
                    onTap: () => _selectTool(Tool.brush),
                  ),
                  _BarButton(
                    icon: Icons.auto_fix_normal,
                    tooltip: 'Tẩy',
                    active: doc.tool == Tool.eraser,
                    onTap: () => _selectTool(Tool.eraser),
                  ),
                  _BarButton(
                    icon: Icons.format_color_fill,
                    tooltip: 'Đổ màu',
                    active: doc.tool == Tool.fill,
                    onTap: () => _selectTool(Tool.fill),
                  ),
                  _BarButton(
                    icon: Icons.layers,
                    tooltip: 'Lớp',
                    active: _panel == _Panel.layers,
                    onTap: () => _toggle(_Panel.layers),
                  ),
                  GestureDetector(
                    onTap: () => _toggle(_Panel.color),
                    child: Container(
                      width: 32,
                      height: 32,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: doc.color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.tooltip, required this.active, required this.onTap});

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      iconSize: 26,
      color: active ? kAccent : Colors.white70,
      icon: Icon(icon),
      onPressed: onTap,
    );
  }
}
