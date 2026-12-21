import 'dart:async';

import '../state/document.dart';
import '../timelapse/timelapse_events.dart';

/// Rebuilds the document as it was after any number of recorded events.
///
/// Replays on a hidden document and keeps a checkpoint every
/// [checkpointEvery] events, so seeking backwards replays at most that many
/// events and seeking forwards continues from where it is.
class HistoryReplayer {
  HistoryReplayer(this.events, {required int startWidth, required int startHeight})
      : doc = DrawingDocument(width: startWidth, height: startHeight, recordTimelapse: false) {
    _checkpoints[0] = doc.captureState();
  }

  static const int checkpointEvery = 32;

  final List<TimelapseEvent> events;

  /// The document at [position]. Read it, do not edit it.
  final DrawingDocument doc;

  final Map<int, DocState> _checkpoints = <int, DocState>{};
  int _position = 0;

  /// Number of events applied: 0 is the empty canvas, [events].length now.
  int get position => _position;

  Future<void>? _busy;

  /// Moves to the state after the first [n] events.
  Future<void> seek(int n) async {
    while (_busy != null) {
      await _busy;
    }
    final run = _seek(n.clamp(0, events.length));
    _busy = run;
    try {
      await run;
    } finally {
      _busy = null;
    }
  }

  Future<void> _seek(int n) async {
    if (n < _position) {
      final from = (n ~/ checkpointEvery) * checkpointEvery;
      // Checkpoints are made on the way forward, so this one exists.
      doc.restoreState(_checkpoints[from]!);
      _position = from;
    }
    while (_position < n) {
      await doc.replayEvent(events[_position]);
      _position++;
      if (_position % checkpointEvery == 0) _checkpoints.putIfAbsent(_position, doc.captureState);
    }
  }

  void dispose() => doc.dispose();
}
