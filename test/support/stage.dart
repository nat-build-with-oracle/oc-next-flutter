import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/ui/theme.dart';

/// A window of this size with one button in it, "go", which does [go].
Future<void> stage(
  WidgetTester t,
  void Function(BuildContext) go, {
  double width = 1000,
  double height = 800,
  double words = 1,
  Brightness look = Brightness.light,
}) async {
  t.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  // (what stood open before goes with it)
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(
    MaterialApp(
      theme: appTheme(look),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(words), disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(onPressed: () => go(context), child: const Text('go')),
        ),
      ),
    ),
  );
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
}

/// Scrolls there first: with large words much lies further down.
Future<void> press(WidgetTester t, Finder what) async {
  await t.ensureVisible(what);
  await t.pumpAndSettle();
  await t.tap(what);
  await t.pumpAndSettle();
}
