import 'package:flutter/material.dart';
import '../l10n/l10n.dart';

/// Asks for a non-empty name; null when cancelled.
Future<String?> askName(BuildContext context, {required String title, String initial = '', String? action}) {
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  String? done() {
    final name = controller.text.trim();
    return name.isEmpty ? null : name;
  }

  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 60,
        decoration: InputDecoration(hintText: context.l10n.artworkNameHint),
        onSubmitted: (_) => Navigator.pop(context, done()),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, done()), child: Text(action ?? context.l10n.save)),
      ],
    ),
  ).whenComplete(controller.dispose);
}
