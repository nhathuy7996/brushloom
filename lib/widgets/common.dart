import 'package:flutter/material.dart';

const Color kPanelColor = Color(0xF21F1F22);
const Color kAccent = Colors.lightBlueAccent;

/// Rounded floating panel used for brushes, colours and layers.
class PanelCard extends StatelessWidget {
  const PanelCard({super.key, required this.child, this.width = 320});

  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kPanelColor,
      elevation: 12,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    );
  }
}

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
