import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/clipboard_image.dart';
import '../services/exporter.dart';
import '../services/openraster.dart';
import '../services/project_store.dart';
import '../state/document.dart';
import '../timelapse/timelapse_codec.dart';
import '../widgets/dialogs.dart';
import 'studio_screen.dart';

/// Home screen: every saved artwork, newest first. Open one to keep drawing,
/// or start a new one / import a file.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, this.store});

  /// Storage to use; the device's own when null (tests pass a memory one).
  final ProjectStore? store;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  ProjectStore? _store;
  List<ProjectInfo>? _projects;
  Object? _error;

  /// Project being opened or imported (shows a spinner, blocks other taps).
  String? _busyId;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      _store = widget.store ?? await ProjectStore.open();
      await _reload();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _reload() async {
    final list = await _store!.list();
    if (mounted) setState(() => _projects = list);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, width: 420));
  }

  bool get _blocked => _busyId != null || _importing;

  // ================================================================ actions

  Future<void> _openStudio(ProjectInfo info,
      {OraDocument? initial, SavedTimelapse? timelapse, bool saveNow = false}) async {
    await Navigator.of(context).push(MaterialPageRoute<ProjectInfo>(
      builder: (_) =>
          StudioScreen(store: _store!, project: info, initial: initial, timelapse: timelapse, saveNow: saveNow),
    ));
    await _reload();
  }

  Future<void> _open(ProjectInfo info) async {
    if (_blocked) return;
    setState(() => _busyId = info.id);
    OraDocument? initial;
    SavedTimelapse? timelapse;
    try {
      final bytes = await _store!.readOra(info.id);
      if (bytes != null) initial = await readOpenRaster(bytes);
    } catch (e) {
      _snack('Không mở được "${info.name}": $e');
      if (mounted) setState(() => _busyId = null);
      return;
    }
    // A damaged time-lapse must not stop the artwork from opening.
    var timelapseLost = false;
    try {
      final bytes = initial == null ? null : await _store!.readTimelapse(info.id);
      if (bytes != null) timelapse = await TimelapseCodec.decode(bytes);
    } catch (_) {
      timelapseLost = true;
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    if (timelapseLost) _snack('Không đọc được time-lapse cũ; time-lapse sẽ bắt đầu lại từ bức tranh hiện tại.');
    await _openStudio(info, initial: initial, timelapse: timelapse);
  }

  Future<void> _create() async {
    if (_blocked) return;
    final suggested = await _store!.nextName();
    if (!mounted) return;
    final spec = await showDialog<_NewArtwork>(
      context: context,
      builder: (_) => _NewArtworkDialog(suggestedName: suggested),
    );
    if (spec == null || !mounted) return;
    final info = await _store!.create(name: spec.name, width: spec.width, height: spec.height);
    if (!mounted) return;
    await _openStudio(info, saveNow: true);
  }

  /// A layered .ora opens as it is; any other picture becomes a one-layer
  /// artwork of the picture's own size.
  Future<void> _importBytes(Uint8List bytes, String fileName) async {
    final name = _baseName(fileName);
    final OraDocument doc;
    if (fileName.toLowerCase().endsWith('.ora') || isOpenRaster(bytes)) {
      doc = await readOpenRaster(bytes);
    } else {
      final image = await decodeImageFile(bytes);
      doc = OraDocument(image.width, image.height, <LoadedLayer>[LoadedLayer(name: name, image: image)]);
    }
    final info = await _store!.create(name: name, width: doc.width, height: doc.height);
    if (!mounted) return;
    setState(() => _importing = false);
    await _openStudio(info, initial: doc, saveNow: true);
  }

  Future<void> _import(String source) async {
    if (_blocked) return;
    setState(() => _importing = true);
    try {
      switch (source) {
        case 'file':
        case 'photo':
          final file = await FilePicker.pickFile(type: source == 'photo' ? FileType.image : FileType.any);
          if (file == null) break;
          await _importBytes(await file.readAsBytes(), file.name);
        case 'paste':
          final bytes = await readClipboardImage();
          if (bytes == null) {
            _snack('Clipboard không có ảnh');
            break;
          }
          await _importBytes(bytes, 'Ảnh dán.png');
      }
    } catch (e) {
      _snack('Không nhập được file: $e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _rename(ProjectInfo info) async {
    final name = await askName(context, title: 'Đổi tên tác phẩm', initial: info.name);
    if (name == null || name == info.name) return;
    await _store!.rename(info, name);
    await _reload();
  }

  Future<void> _duplicate(ProjectInfo info) async {
    await _store!.duplicate(info);
    await _reload();
    _snack('Đã nhân bản "${info.name}"');
  }

  Future<void> _share(ProjectInfo info, Rect origin) async {
    final bytes = await _store!.readOra(info.id);
    if (bytes == null) {
      _snack('Tác phẩm này còn trống');
      return;
    }
    await shareFile(bytes, mimeType: 'image/openraster', extension: 'ora', fileName: info.name, origin: origin);
  }

  Future<void> _sharePng(ProjectInfo info, Rect origin) async {
    final bytes = await _store!.readOra(info.id);
    if (bytes == null) {
      _snack('Tác phẩm này còn trống');
      return;
    }
    final merged = mergedImageOf(bytes);
    if (merged == null) {
      _snack('File thiếu ảnh gộp, hãy mở tác phẩm rồi xuất PNG');
      return;
    }
    await shareFile(merged, mimeType: 'image/png', extension: 'png', fileName: info.name, origin: origin);
  }

  Future<void> _delete(ProjectInfo info) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xoá "${info.name}"?'),
        content: const Text('Tác phẩm, các lớp và time-lapse sẽ bị xoá vĩnh viễn khỏi máy, không khôi phục được.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _store!.delete(info.id);
    await _reload();
  }

  Future<void> _showMenu(ProjectInfo info, Offset at) async {
    if (_blocked) return;
    final origin = Rect.fromCenter(center: at, width: 2, height: 2);
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(origin, Offset.zero & overlay.size),
      items: const <PopupMenuEntry<String>>[
        PopupMenuItem<String>(value: 'rename', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Đổi tên'))),
        PopupMenuItem<String>(value: 'duplicate', child: ListTile(leading: Icon(Icons.copy_outlined), title: Text('Nhân bản'))),
        PopupMenuItem<String>(value: 'share', child: ListTile(leading: Icon(Icons.ios_share), title: Text('Chia sẻ .ora (nhiều lớp)'))),
        PopupMenuItem<String>(value: 'png', child: ListTile(leading: Icon(Icons.image_outlined), title: Text('Chia sẻ PNG'))),
        PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'delete',
          child: ListTile(leading: Icon(Icons.delete_outline, color: Colors.redAccent), title: Text('Xoá')),
        ),
      ],
    );
    try {
      switch (choice) {
        case 'rename':
          await _rename(info);
        case 'duplicate':
          await _duplicate(info);
        case 'share':
          await _share(info, origin);
        case 'png':
          await _sharePng(info, origin);
        case 'delete':
          await _delete(info);
      }
    } catch (e) {
      _snack('Lỗi: $e');
    }
  }

  static String _baseName(String file) {
    final dot = file.lastIndexOf('.');
    final base = (dot > 0 ? file.substring(0, dot) : file).trim();
    return base.isEmpty ? 'Ảnh' : base;
  }

  // ================================================================== build

  @override
  Widget build(BuildContext context) {
    final projects = _projects;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): _create,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _create,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF1C1C1E),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _header(projects),
                Expanded(
                  child: _error != null
                      ? Center(child: Text('Không mở được kho tác phẩm: $_error'))
                      : projects == null
                          ? const Center(child: CircularProgressIndicator())
                          : projects.isEmpty
                              ? _empty()
                              : _grid(projects),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(List<ProjectInfo>? projects) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 18, 20, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Thư viện', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                Text(
                  projects == null ? 'Brushloom' : 'Brushloom · ${projects.length} tác phẩm',
                  style: const TextStyle(color: Colors.white54),
                ),
              ],
            ),
          ),
          if (_importing)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          PopupMenuButton<String>(
            enabled: _store != null && !_blocked,
            tooltip: 'Nhập',
            onSelected: _import,
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'file',
                child: ListTile(leading: Icon(Icons.folder_open), title: Text('Từ Tệp (.ora nhiều lớp / ảnh)')),
              ),
              PopupMenuItem<String>(
                value: 'photo',
                child: ListTile(leading: Icon(Icons.photo_library_outlined), title: Text('Từ thư viện ảnh')),
              ),
              PopupMenuItem<String>(
                value: 'paste',
                child: ListTile(leading: Icon(Icons.content_paste), title: Text('Dán ảnh từ clipboard')),
              ),
            ],
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[Icon(Icons.file_download_outlined), SizedBox(width: 6), Text('Nhập')],
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _store == null || _blocked ? null : _create,
            icon: const Icon(Icons.add),
            label: const Text('Tác phẩm mới'),
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.brush_outlined, size: 64, color: Colors.white24),
          const SizedBox(height: 16),
          const Text('Chưa có tác phẩm nào', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text('Tạo canvas mới hoặc nhập file .ora / ảnh để bắt đầu.', style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _store == null ? null : _create,
            icon: const Icon(Icons.add),
            label: const Text('Tạo tác phẩm đầu tiên'),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<ProjectInfo> projects) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 300,
        mainAxisSpacing: 22,
        crossAxisSpacing: 22,
        childAspectRatio: 0.86,
      ),
      itemCount: projects.length,
      itemBuilder: (context, i) {
        final p = projects[i];
        return _ProjectCard(
          // Modified time in the key: a saved edit reloads the thumbnail.
          key: ValueKey<String>('${p.id}@${p.modified.microsecondsSinceEpoch}'),
          info: p,
          thumbnail: _store!.thumbnail(p.id),
          busy: _busyId == p.id,
          onOpen: () => _open(p),
          onMenu: (at) => _showMenu(p, at),
        );
      },
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    super.key,
    required this.info,
    required this.thumbnail,
    required this.busy,
    required this.onOpen,
    required this.onMenu,
  });

  final ProjectInfo info;
  final Future<Uint8List?> thumbnail;
  final bool busy;
  final VoidCallback onOpen;
  final ValueChanged<Offset> onMenu;

  static String _when(DateTime t) {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final time = '${two(t.hour)}:${two(t.minute)}';
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(t.year, t.month, t.day);
    if (day == today) return 'Hôm nay $time';
    if (day == today.subtract(const Duration(days: 1))) return 'Hôm qua $time';
    return '${two(t.day)}/${two(t.month)}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final aspect = info.width / info.height;
    return GestureDetector(
      onTap: onOpen,
      onLongPressStart: (d) => onMenu(d.globalPosition),
      onSecondaryTapDown: (d) => onMenu(d.globalPosition),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                // Fit the artwork's own shape inside the cell.
                final w = math.min(box.maxWidth, box.maxHeight * aspect);
                final h = w / aspect;
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: w,
                    height: h,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(color: Color(0x80000000), blurRadius: 12, offset: Offset(0, 4)),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        FutureBuilder<Uint8List?>(
                          future: thumbnail,
                          builder: (context, snap) {
                            final bytes = snap.data;
                            if (bytes == null) return const SizedBox.shrink();
                            return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
                          },
                        ),
                        if (busy)
                          const ColoredBox(
                            color: Color(0x66000000),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      info.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${info.width}×${info.height} · ${info.layerCount} lớp · ${_when(info.modified)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Builder(
                builder: (context) => IconButton(
                  tooltip: 'Tuỳ chọn',
                  icon: const Icon(Icons.more_horiz, color: Colors.white70),
                  onPressed: () {
                    final box = context.findRenderObject()! as RenderBox;
                    onMenu(box.localToGlobal(box.size.center(Offset.zero)));
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================ new artwork

class _NewArtwork {
  const _NewArtwork(this.name, this.width, this.height);
  final String name;
  final int width;
  final int height;
}

class _Preset {
  const _Preset(this.label, this.width, this.height);
  final String label;
  final int width;
  final int height;
}

class _NewArtworkDialog extends StatefulWidget {
  const _NewArtworkDialog({required this.suggestedName});

  final String suggestedName;

  @override
  State<_NewArtworkDialog> createState() => _NewArtworkDialogState();
}

class _NewArtworkDialogState extends State<_NewArtworkDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.suggestedName);
  final TextEditingController _w = TextEditingController(text: '2048');
  final TextEditingController _h = TextEditingController(text: '2048');
  int _selected = 0;

  static const int _minEdge = 64;

  List<_Preset> _presets(BuildContext context) {
    final mq = MediaQuery.of(context);
    final px = mq.size * mq.devicePixelRatio;
    final long = math.min(kMaxCanvasEdge, math.max(px.width, px.height).round());
    final short = math.min(kMaxCanvasEdge, math.min(px.width, px.height).round());
    return <_Preset>[
      _Preset('Màn hình (ngang)', long, short),
      _Preset('Màn hình (dọc)', short, long),
      const _Preset('Vuông', 2048, 2048),
      const _Preset('4:3 ngang', 2048, 1536),
      const _Preset('Full HD', 1920, 1080),
      const _Preset('4K', 3840, 2160),
      const _Preset('A4 · 300 dpi', 2480, 3508),
    ];
  }

  @override
  void dispose() {
    _name.dispose();
    _w.dispose();
    _h.dispose();
    super.dispose();
  }

  int? _edge(TextEditingController c) {
    final v = int.tryParse(c.text.trim());
    return v == null || v < _minEdge || v > kMaxCanvasEdge ? null : v;
  }

  @override
  Widget build(BuildContext context) {
    final presets = _presets(context);
    final custom = _selected == presets.length;
    final size = custom
        ? (_edge(_w) == null || _edge(_h) == null ? null : (_edge(_w)!, _edge(_h)!))
        : (presets[_selected].width, presets[_selected].height);
    final name = _name.text.trim();
    final valid = size != null && name.isNotEmpty;

    Widget option(int index, String label, String detail) => ChoiceChip(
          label: Text('$label  ·  $detail'),
          selected: _selected == index,
          onSelected: (_) => setState(() => _selected = index),
        );

    return AlertDialog(
      title: const Text('Tác phẩm mới'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _name,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Tên'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              const Text('Kích thước canvas (px)', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (var i = 0; i < presets.length; i++)
                    option(i, presets[i].label, '${presets[i].width}×${presets[i].height}'),
                  ChoiceChip(
                    label: const Text('Tự chọn'),
                    selected: custom,
                    onSelected: (_) => setState(() => _selected = presets.length),
                  ),
                ],
              ),
              if (custom) ...<Widget>[
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(child: _numberField(_w, 'Rộng')),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('×')),
                    Expanded(child: _numberField(_h, 'Cao')),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Mỗi cạnh từ $_minEdge đến $kMaxCanvasEdge px.',
                  style: TextStyle(color: size == null ? Colors.orangeAccent : Colors.white54, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, _NewArtwork(name, size.$1, size.$2)) : null,
          child: const Text('Tạo'),
        ),
      ],
    );
  }

  Widget _numberField(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label, suffixText: 'px'),
        onChanged: (_) => setState(() {}),
      );
}
