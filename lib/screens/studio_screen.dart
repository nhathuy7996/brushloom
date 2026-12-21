import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/brush.dart';
import '../services/clipboard_image.dart';
import '../services/exporter.dart';
import '../services/openraster.dart';
import '../services/project_store.dart';
import '../state/document.dart';
import '../state/view_transform.dart';
import '../timelapse/timelapse_codec.dart';
import '../timelapse/timelapse_screen.dart';
import '../widgets/brush_panel.dart';
import '../widgets/color_panel.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/drawing_canvas.dart';
import '../widgets/layers_panel.dart';
import '../widgets/side_bar.dart';
import '../l10n/l10n.dart';
import '../services/app_settings.dart';
import '../history/history_screen.dart';
import '../assist/assist_sheet.dart';

enum _Panel { none, brush, layers, color }

/// Drawing screen for one artwork of the gallery. Changes are saved on their
/// own: a few seconds after the last edit, when the app goes to the
/// background, and when going back to the gallery.
class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    required this.store,
    required this.settings,
    required this.project,
    this.initial,
    this.timelapse,
    this.saveNow = false,
  });

  final ProjectStore store;
  final AppSettings settings;
  final ProjectInfo project;

  /// Layers to start from; null starts an empty canvas of the project's size.
  final OraDocument? initial;

  /// Time-lapse saved with [initial]; it continues from where it stopped.
  final SavedTimelapse? timelapse;

  /// Save right away even without edits (imported files, new artworks).
  final bool saveNow;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> with WidgetsBindingObserver implements HistoryActions {
  final DrawingDocument doc = DrawingDocument();
  final ViewTransform view = ViewTransform();
  _Panel _panel = _Panel.none;
  StreamSubscription<String>? _messages;
  StreamSubscription<Uint8List>? _pastes;

  late ProjectInfo _project = widget.project;
  int? _savedSignature;
  Timer? _autosave;
  Future<void>? _saving;
  bool _saveFailed = false;
  bool _leaving = false;

  static const Duration _autosaveDelay = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final timelapse = widget.timelapse;
    if (initial != null && timelapse != null && initial.hasLayerIds) {
      doc.restore(
        width: initial.width,
        height: initial.height,
        layers: initial.layers,
        activeIndex: initial.activeIndex,
        nextLayerId: initial.nextLayerId!,
        nextLayerNumber: initial.nextLayerNumber ?? initial.layers.length + 1,
        timelapseStartWidth: timelapse.startWidth,
        timelapseStartHeight: timelapse.startHeight,
        events: timelapse.events,
      );
    } else if (initial != null) {
      doc.loadLayers(initial.width, initial.height, initial.layers, activeIndex: initial.activeIndex);
    } else {
      doc.newCanvas(width: _project.width, height: _project.height);
    }
    doc.setSmoothing(widget.settings.smoothing);
    if (!widget.saveNow) _savedSignature = doc.contentSignature;
    doc.addListener(_onDocChanged);
    WidgetsBinding.instance.addObserver(this);
    if (widget.saveNow) _scheduleSave(Duration.zero);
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
    _pastes = keyboardPastedImages.listen((bytes) => _addImage(bytes, name: tr.pastedImageName));
  }

  // ============================================================== autosave

  bool get _dirty => doc.contentSignature != _savedSignature;

  void _onDocChanged() {
    // Smoothing is an app preference: remember it for the next artwork.
    widget.settings.setSmoothing(doc.smoothing);
    if (_dirty) _scheduleSave(_autosaveDelay);
  }

  void _scheduleSave(Duration delay) {
    _autosave?.cancel();
    _autosave = Timer(delay, () {
      // Never in the middle of a stroke or a flood fill.
      if (doc.currentStroke != null || doc.fillBusy) {
        _scheduleSave(const Duration(seconds: 2));
      } else {
        _save();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // iOS gives a moment before suspending the app: save what is there.
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _save();
    }
  }

  /// Saves if anything changed; waits for a save already running first.
  Future<void> _save() async {
    _autosave?.cancel();
    while (_saving != null) {
      await _saving;
    }
    if (!_dirty) return;
    final run = _writeProject();
    _saving = run;
    try {
      await run;
    } finally {
      _saving = null;
    }
  }

  Future<void> _writeProject() async {
    final signature = doc.contentSignature;
    try {
      final merged = await doc.compositePng(transparent: true);
      final thumb = await doc.compositePng(maxEdge: 512);
      if (merged == null || thumb == null) throw StateError(tr.renderFailed);
      final ora = await writeOpenRaster(doc, merged: merged, thumbnail: thumb);
      final timelapse = await TimelapseCodec.encode(doc);
      final info = _project.copyWith(
        width: doc.width,
        height: doc.height,
        layerCount: doc.layers.length,
        modified: DateTime.now(),
      );
      await widget.store.save(info, ora: ora, thumbnail: thumb, timelapse: timelapse);
      _project = info;
      _savedSignature = signature;
      if (_saveFailed && mounted) setState(() => _saveFailed = false);
    } catch (e) {
      if (mounted) {
        setState(() => _saveFailed = true);
        _snack(context.l10n.saveFailed('$e'));
      }
    }
    // Edits made while saving get their own save.
    if (_dirty && mounted && !_leaving) _scheduleSave(_autosaveDelay);
  }

  Future<void> _backToGallery() async {
    if (_leaving) return;
    doc.cancelStroke();
    setState(() => _leaving = true);
    await _save();
    if (!mounted) return;
    if (_dirty) {
      // Saving failed: do not throw the drawing away silently.
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.notSavedTitle),
          content: Text(context.l10n.notSavedBody),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.stay)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.l10n.discardChanges)),
          ],
        ),
      );
      if (leave != true) {
        if (mounted) setState(() => _leaving = false);
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(_project);
  }

  Future<void> _rename() async {
    final name = await askName(context, title: context.l10n.renameArtwork, initial: _project.name);
    if (name == null || name == _project.name) return;
    try {
      _project = await widget.store.rename(_project, name);
      if (mounted) setState(() {});
    } catch (e) {
      _snack(context.l10n.renameFailed('$e'));
    }
  }

  @override
  void dispose() {
    _autosave?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    doc.removeListener(_onDocChanged);
    _messages?.cancel();
    _pastes?.cancel();
    doc.dispose();
    view.dispose();
    super.dispose();
  }

  void _toggle(_Panel p) => setState(() => _panel = _panel == p ? _Panel.none : p);

  /// Tapping the active tool again opens its settings (like Procreate).
  void _selectTool(Tool t) {
    if (doc.tool == t && t != Tool.move) {
      _toggle(_Panel.brush);
    } else {
      doc.setTool(t);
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.exportImageFailed('$e'))));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<T?> _busy<T>(Future<T> Function() work) async {
    if (_exporting) return null;
    setState(() => _exporting = true);
    try {
      return await work();
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Decodes an image file and adds it as a new layer (big photos are
  /// decoded at most 4096 px on the long side).
  Future<void> _addImage(Uint8List bytes, {required String name}) async {
    try {
      doc.addImageLayer(await decodeImageFile(bytes), name: name);
    } catch (e) {
      _snack(context.l10n.readImageFailed('$e'));
    }
  }

  Future<void> _paste() async {
    final bytes = await readClipboardImage();
    if (bytes == null) {
      _snack(kIsWeb ? context.l10n.clipboardWebHint : context.l10n.clipboardNoImage);
      return;
    }
    await _addImage(bytes, name: tr.pastedImageName);
  }

  Future<void> _importPhoto() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;
      await _addImage(await file.readAsBytes(), name: _baseName(file.name));
    } catch (e) {
      _snack(context.l10n.openImageFailed('$e'));
    }
  }

  /// Files app: an image becomes a new layer. Layered .ora files open as
  /// their own artwork from the gallery.
  Future<void> _openFile() async {
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (file.name.toLowerCase().endsWith('.ora') || isOpenRaster(bytes)) {
        _snack(context.l10n.oraOpensInGallery);
        return;
      }
      await _addImage(bytes, name: _baseName(file.name));
    } catch (e) {
      _snack(context.l10n.openFileFailed('$e'));
    }
  }

  Future<void> _saveOra() async {
    await _busy(() async {
      try {
        final merged = await doc.exportPng(transparent: true);
        if (merged == null) return;
        final bytes = await writeOpenRaster(doc, merged: merged);
        if (!mounted) return;
        final size = MediaQuery.sizeOf(context);
        await shareFile(bytes,
            mimeType: 'image/openraster',
            extension: 'ora',
            fileName: _project.name,
            origin: Rect.fromLTWH(0, 0, size.width / 3, 60));
      } catch (e) {
        _snack(context.l10n.saveOraFailed('$e'));
      }
    });
  }

  static String _baseName(String file) {
    final dot = file.lastIndexOf('.');
    final base = dot > 0 ? file.substring(0, dot) : file;
    return base.isEmpty ? tr.imageDefaultName : base;
  }

  void _openAssist() {
    doc.cancelStroke();
    setState(() => _panel = _Panel.none);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF242427),
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => AssistSheet(doc: doc, settings: widget.settings),
    );
  }

  void _openHistory() {
    doc.cancelStroke();
    setState(() => _panel = _Panel.none);
    Navigator.of(context).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => HistoryScreen(doc: doc, actions: this)),
    );
  }

  static List<LoadedLayer> _layersOf(DrawingDocument d) => <LoadedLayer>[
        for (final l in d.layers)
          LoadedLayer(
            name: l.name,
            image: l.image,
            opacity: l.opacity,
            visible: l.visible,
            blendMode: l.blendMode,
            hiddenInTimelapse: d.isHiddenInTimelapse(l),
            id: l.id,
          ),
      ];

  @override
  void restore(DrawingDocument past) => doc.restoreLayers(_layersOf(past), activeIndex: past.activeIndex);

  @override
  void recoverLayer(Layer layer) => doc.addImageLayer(layer.image, name: tr.restoredLayerName(layer.name));

  @override
  Future<String?> branch(DrawingDocument past, int steps) async {
    final merged = await past.compositePng(transparent: true);
    final thumb = await past.compositePng(maxEdge: 512);
    if (merged == null || thumb == null) throw StateError(tr.renderFailed);
    final ora = await writeOpenRaster(past, merged: merged, thumbnail: thumb);
    // The branch keeps the history up to that moment, so it can be
    // rewound and its time-lapse plays from the start.
    final timelapse = await TimelapseCodec.encodeEvents(
      doc.timelapseEvents.sublist(0, steps),
      startWidth: doc.timelapseStartWidth,
      startHeight: doc.timelapseStartHeight,
    );
    final name = tr.branchName(_project.name);
    final info = (await widget.store.create(name: name, width: past.width, height: past.height))
        .copyWith(layerCount: past.layers.length);
    await widget.store.save(info, ora: ora, thumbnail: thumb, timelapse: timelapse);
    return name;
  }

  void _openTimelapse() {
    doc.cancelStroke();
    setState(() => _panel = _Panel.none);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => TimelapseScreen(doc: doc, settings: widget.settings, name: _project.name),
      ),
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
        // The web gets ⌘V as a page paste event (see keyboardPastedImages).
        if (!kIsWeb) const SingleActivator(LogicalKeyboardKey.keyV, meta: true): _paste,
        if (!kIsWeb) const SingleActivator(LogicalKeyboardKey.keyV, control: true): _paste,
        const SingleActivator(LogicalKeyboardKey.keyB): () => doc.setTool(Tool.brush),
        const SingleActivator(LogicalKeyboardKey.keyE): () => doc.setTool(Tool.eraser),
        const SingleActivator(LogicalKeyboardKey.keyG): () => doc.setTool(Tool.fill),
        const SingleActivator(LogicalKeyboardKey.keyI): () => doc.setTool(Tool.eyedropper),
        const SingleActivator(LogicalKeyboardKey.keyV): () => doc.setTool(Tool.move),
      },
      child: PopScope(
        // The iOS back swipe goes through the same save as the button.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _backToGallery();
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
                  // Never taller than the screen: the layers panel scrolls its
                  // list (its buttons stay in view), the others scroll whole.
                  Positioned(
                    top: top + 60,
                    right: 12,
                    bottom: 12 + MediaQuery.paddingOf(context).bottom,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: switch (_panel) {
                        _Panel.brush => SingleChildScrollView(child: BrushPanel(doc: doc)),
                        _Panel.color => SingleChildScrollView(child: ColorPanel(doc: doc)),
                        _Panel.layers => LayersPanel(doc: doc),
                        _Panel.none => const SizedBox.shrink(),
                      },
                    ),
                  ),
              ],
            ),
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
                  TextButton.icon(
                    onPressed: _leaving ? null : _backToGallery,
                    icon: const Icon(Icons.grid_view_rounded),
                    label: Text(context.l10n.galleryTitle),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.menu),
                    onSelected: (v) {
                      switch (v) {
                        case 'fit':
                          view.fit(doc.size);
                        case 'png':
                          _export(transparent: false);
                        case 'png-alpha':
                          _export(transparent: true);
                        case 'assist':
                          _openAssist();
                        case 'history':
                          _openHistory();
                        case 'timelapse':
                          _openTimelapse();
                        case 'paste':
                          _paste();
                        case 'photo':
                          _importPhoto();
                        case 'open':
                          _openFile();
                        case 'ora':
                          _saveOra();
                      }
                    },
                    itemBuilder: (context) {
                      final l = context.l10n;
                      PopupMenuItem<String> item(String value, IconData? icon, String text) => PopupMenuItem<String>(
                            value: value,
                            child: icon == null ? Text(text) : ListTile(leading: Icon(icon), title: Text(text)),
                          );
                      return <PopupMenuEntry<String>>[
                        item('paste', Icons.content_paste, l.pasteFromClipboard),
                        item('photo', Icons.photo_library_outlined, l.menuImportPhoto),
                        item('open', Icons.folder_open, l.menuImportFile),
                        item('ora', Icons.layers_outlined, l.menuShareOra),
                        const PopupMenuDivider(),
                        item('png', null, l.exportPng),
                        item('png-alpha', null, l.exportPngTransparent),
                        item('assist', null, l.assistMenu),
                        item('history', null, l.historyMenu),
                        item('timelapse', null, l.menuTimelapse),
                        const PopupMenuDivider(),
                        item('fit', null, l.fitScreen),
                      ];
                    },
                  ),
                  Flexible(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: _rename,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Text(
                          _project.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                  if (_saveFailed)
                    Tooltip(
                      message: context.l10n.lastSaveFailed,
                      child: const Icon(Icons.cloud_off, size: 18, color: Colors.orangeAccent),
                    ),
                  IconButton(
                    tooltip: context.l10n.fitScreen,
                    icon: const Icon(Icons.fit_screen),
                    onPressed: () => view.fit(doc.size),
                  ),
                  const Spacer(),
                  if (doc.fillBusy || _exporting || _leaving)
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  _BarButton(
                    icon: Icons.brush,
                    tooltip: context.l10n.toolBrushHint,
                    active: doc.tool == Tool.brush,
                    onTap: () => _selectTool(Tool.brush),
                  ),
                  _BarButton(
                    icon: Icons.auto_fix_normal,
                    tooltip: context.l10n.toolEraser,
                    active: doc.tool == Tool.eraser,
                    onTap: () => _selectTool(Tool.eraser),
                  ),
                  _BarButton(
                    icon: Icons.format_color_fill,
                    tooltip: context.l10n.toolFill,
                    active: doc.tool == Tool.fill,
                    onTap: () => _selectTool(Tool.fill),
                  ),
                  _BarButton(
                    icon: Icons.open_with,
                    tooltip: context.l10n.toolMoveHint,
                    active: doc.tool == Tool.move,
                    onTap: () => _selectTool(Tool.move),
                  ),
                  _BarButton(
                    icon: Icons.layers,
                    tooltip: context.l10n.layers,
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
