import 'package:flutter/material.dart';

import '../models/brush.dart';
import '../state/document.dart';
import 'common.dart';
import '../l10n/l10n.dart';

/// Layer list (top of the list = top of the stack). Drag the handle to reorder.
class LayersPanel extends StatelessWidget {
  const LayersPanel({super.key, required this.doc});

  final DrawingDocument doc;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: doc,
      builder: (context, _) {
        final layers = doc.layers;
        final n = layers.length;
        final active = doc.activeLayer;
        return PanelCard(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PanelTitle(
                context.l10n.layers,
                trailing: IconButton(
                  tooltip: context.l10n.addLayer,
                  icon: const Icon(Icons.add),
                  onPressed: doc.addLayer,
                ),
              ),
              // Takes the room left by the controls below and scrolls, so with
              // many layers the buttons stay on screen.
              Flexible(
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  buildDefaultDragHandles: false,
                  itemCount: n,
                  onReorderItem: (oldD, newD) => doc.moveLayer(n - 1 - oldD, n - 1 - newD),
                  itemBuilder: (context, d) {
                    final i = n - 1 - d;
                    final layer = layers[i];
                    return _LayerTile(
                      key: ValueKey<int>(layer.id),
                      layer: layer,
                      hiddenInTimelapse: doc.isHiddenInTimelapse(layer),
                      displayIndex: d,
                      selected: i == doc.activeIndex,
                      onTap: () => doc.selectLayer(i),
                      onToggleVisible: () => doc.toggleVisibility(i),
                    );
                  },
                ),
              ),
              const Divider(height: 20),
              Text(context.l10n.layerOpacity(active.name, (active.opacity * 100).round())),
              Slider(
                value: active.opacity,
                onChangeStart: (_) => doc.beginLayerOpacityChange(),
                onChanged: (v) => doc.setLayerOpacity(doc.activeIndex, v),
              ),
              Row(
                children: <Widget>[
                  Text(context.l10n.blend),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<BlendMode>(
                      isExpanded: true,
                      value: active.blendMode,
                      menuMaxHeight: 420,
                      items: <DropdownMenuItem<BlendMode>>[
                        for (final mode in kLayerBlendModes)
                          DropdownMenuItem<BlendMode>(value: mode, child: Text(blendModeLabel(mode))),
                      ],
                      onChanged: (m) {
                        if (m != null) doc.setLayerBlendMode(doc.activeIndex, m);
                      },
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                secondary: const Icon(Icons.videocam_off_outlined),
                title: Text(context.l10n.hideFromTimelapse),
                subtitle: Text(context.l10n.hideFromTimelapseHint),
                value: doc.isHiddenInTimelapse(active),
                onChanged: (v) => doc.setHiddenInTimelapse(doc.activeIndex, v),
              ),
              Wrap(
                spacing: 2,
                children: <Widget>[
                  _Action(Icons.copy, context.l10n.duplicate, () => doc.duplicateLayer(doc.activeIndex)),
                  _Action(
                    Icons.vertical_align_bottom,
                    context.l10n.mergeDown,
                    doc.activeIndex > 0 ? () => doc.mergeDown(doc.activeIndex) : null,
                  ),
                  _Action(Icons.layers_clear, context.l10n.clearLayer, () => doc.clearLayer(doc.activeIndex)),
                  _Action(Icons.delete_outline, context.l10n.deleteLayer, () => doc.deleteLayer(doc.activeIndex)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.onPressed);

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label));
  }
}

class _LayerTile extends StatelessWidget {
  const _LayerTile({
    super.key,
    required this.layer,
    required this.hiddenInTimelapse,
    required this.displayIndex,
    required this.selected,
    required this.onTap,
    required this.onToggleVisible,
  });

  final Layer layer;
  final bool hiddenInTimelapse;
  final int displayIndex;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onToggleVisible;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? kAccent.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: <Widget>[
                Container(
                  width: 64,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: selected ? kAccent : Colors.white24, width: 2),
                  ),
                  child: RawImage(image: layer.image, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        layer.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: layer.visible ? Colors.white : Colors.white38),
                      ),
                      if (layer.blendMode != BlendMode.srcOver)
                        Text(
                          blendModeLabel(layer.blendMode),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: kAccent),
                        ),
                    ],
                  ),
                ),
                if (hiddenInTimelapse)
                  Tooltip(
                    message: context.l10n.hideFromTimelapse,
                    child: const Icon(Icons.videocam_off_outlined, size: 18, color: Colors.amberAccent),
                  ),
                IconButton(
                  icon: Icon(layer.visible ? Icons.visibility : Icons.visibility_off, size: 20),
                  onPressed: onToggleVisible,
                ),
                ReorderableDragStartListener(
                  index: displayIndex,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.drag_handle, color: Colors.white54),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
