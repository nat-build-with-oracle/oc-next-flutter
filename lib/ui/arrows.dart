import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// The arrows of a remote control, or of a keyboard, where Flutter alone would leave somebody stuck.

/// A television: no touch, no camera, nothing to paste from. Asked once, before the first page.
bool isTelevision = false;

Future<void> askTelevision() async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    isTelevision = await const MethodChannel('oc-next/television').invokeMethod<bool>('isTelevision') ?? false;
  } on PlatformException {
    // then it is none
  } on MissingPluginException {
    // (a test)
  }
}

final _ways = {
  LogicalKeyboardKey.arrowUp: TraversalDirection.up,
  LogicalKeyboardKey.arrowDown: TraversalDirection.down,
  LogicalKeyboardKey.arrowLeft: TraversalDirection.left,
  LogicalKeyboardKey.arrowRight: TraversalDirection.right,
};

TraversalDirection? _way(KeyEvent e) {
  final k = HardwareKeyboard.instance;
  return e is KeyUpEvent || k.isAltPressed || k.isMetaPressed || k.isControlPressed || k.isShiftPressed ? null : _ways[e.logicalKey];
}

/// An empty pane may hold the focus, and from there no arrow leads anywhere. Then the first thing in [all] gets it.
KeyEventResult leaveEmpty(FocusScopeNode all, KeyEvent e) {
  final now = primaryFocus;
  if (_way(e) == null || now is! FocusScopeNode || now.traversalDescendants.isNotEmpty) return KeyEventResult.ignored;
  final first = ReadingOrderTraversalPolicy().findFirstFocus(all, ignoreCurrentFocus: true);
  if (first == null || first == now) return KeyEventResult.ignored;
  first.requestFocus();
  return KeyEventResult.handled;
}

/// In a text field the arrows belong to the caret. Android alone has televisions: there an arrow that the caret has no use for leads out.
KeyEventResult leaveField(TextEditingValue v, KeyEvent e, {bool isOneLine = false}) {
  final way = _way(e);
  if (way == null || defaultTargetPlatform != TargetPlatform.android || v.isComposingRangeValid && !v.composing.isCollapsed) return KeyEventResult.ignored;
  final at = v.selection, isAtStart = !at.isValid || at.isCollapsed && at.start == 0, isAtEnd = !at.isValid || at.isCollapsed && at.end == v.text.length;
  final leads = switch (way) {
    TraversalDirection.up => isOneLine || isAtStart || v.text.isEmpty,
    TraversalDirection.down => isOneLine || isAtEnd,
    TraversalDirection.left => isAtStart,
    TraversalDirection.right => isAtEnd,
  };
  return leads && primaryFocus!.focusInDirection(way) ? KeyEventResult.handled : KeyEventResult.ignored;
}

/// Around a text field of one line: see [leaveField].
class LeavesField extends StatelessWidget {
  const LeavesField(this.words, {super.key, required this.child});
  final TextEditingController words;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Focus(canRequestFocus: false, skipTraversal: true, onKeyEvent: (_, e) => leaveField(words.value, e, isOneLine: true), child: child);
}
