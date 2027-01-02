import 'dart:async';

import 'package:flutter/material.dart';

import '../door/trouble.dart';
import '../door/wire.dart' show Body;
import '../state/listing.dart' show colorOf, lettersOf;
import '../state/model.dart';
import '../state/starting.dart';
import '../state/store.dart';
import '../words.dart';
import 'connect_page.dart' show connectWords;
import 'face.dart';
import 'parts.dart';
import 'theme.dart';

/// Whom to talk to: the cats of a purrclaws server, team by team. One press opens an empty chat.
class CatForm extends StatefulWidget {
  const CatForm(this.store, {super.key});
  final Store store;
  @override
  State<CatForm> createState() => _CatFormState();
}

class _CatFormState extends State<CatForm> {
  List<({String folder, String name, String account, String place})>? _cats;
  String? _problem;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  Future<void> _ask() async {
    try {
      final told = await widget.store.ask('/one/folders');
      if (!mounted) return;
      setState(
        () => _cats = [
          for (final c in told is List ? told : const <Object?>[])
            if (c case {'path': final String folder, 'name': final String name, 'account': final String account, 'place': final String place})
              (folder: folder, name: name, account: account, place: place),
        ],
      );
    } on DoorTrouble catch (e) {
      if (mounted) setState(() => _problem = connectWords(e, widget.store.kind));
    }
  }

  Future<void> _open(String folder, String account) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final pages = Navigator.of(context);
    try {
      await newChat(widget.store, folder: folder, account: account);
      if (mounted) pages.pop();
    } on DoorTrouble catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _problem = connectWords(e, widget.store.kind);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), cats = _cats ?? const [], looks = {for (final r in everybody(widget.store)) r.body.cwd: r.soul};
    return Material(
      color: t.side,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + MediaQuery.paddingOf(context).bottom),
        children: [
          Row(
            children: [
              Expanded(child: Semantics(header: true, child: Txt(L('แชทใหม่กับใคร', 'New chat with'), Role.heading))),
              RoundButton(Icons.close, L('ปิด', 'Close'), () => Navigator.pop(context)),
            ],
          ),
          if (_problem case final p?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Semantics(liveRegion: true, child: Txt(p, Role.preview, color: t.danger)),
            ),
          if (_cats != null && cats.isEmpty)
            Nothing(
              Icons.pets_outlined,
              L('ยังไม่มีแมวในทีม', 'No cats in any team'),
              L('เพิ่มทีมในหน้าเว็บของ purrclaws ก่อน', 'Add a team on the web page of purrclaws first'),
            ),
          for (final place in {for (final c in cats) c.place}) ...[
            SectionHead(place),
            PaperCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final c in cats.where((c) => c.place == place))
                    Press(
                      onTap: _isBusy ? null : () => _open(c.folder, c.account),
                      radius: 0,
                      label: c.name,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: T.touch),
                          child: Row(
                            children: [
                              Face(
                                looks[c.folder] ?? SoulLook(id: Body.soulOf(c.folder), name: c.name, color: colorOf(c.name), letters: lettersOf(c.name)),
                                size: 32,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Txt(c.name, Role.body, lines: 1)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
