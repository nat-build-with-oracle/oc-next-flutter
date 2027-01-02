import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'demo/demo_store.dart';
import 'desk/desk_page.dart';
import 'door/door.dart';
import 'door/door_client.dart';
import 'purr/purr_door.dart';
import 'state/door_store.dart';
import 'state/keep.dart';
import 'state/pairing.dart';
import 'state/store.dart';
import 'ui/chat_page.dart';
import 'ui/connect_page.dart';
import 'ui/home.dart';
import 'ui/picking.dart';
import 'ui/theme.dart';
import 'ui/tree_view.dart' show ListLook;
import 'words.dart';

/// The way in while there is no Mac, and everybody as soon as there is one.
class OneApp extends StatefulWidget {
  const OneApp({super.key, required this.vault, required this.keep, required this.looks, this.opens, this.stands, this.isDesk = false});

  /// Oracle Desk instead of Oracle One: the same way in, the same key and the same Mac, and another first page
  final bool isDesk;

  final PairingVault vault;

  /// what was said on the Mac, and the person's own language and colours
  final Keep keep, looks;

  /// a chat that stands open from the start
  final String? opens;

  /// Done as soon as the window can be seen. Given where the safe of the system may ask for a password and stops the whole app until it
  /// has it: on Linux. Without it there was no window at all, and nobody knew why.
  final Future<void> Function()? stands;
  @override
  State<OneApp> createState() => _OneAppState();
}

class _OneAppState extends State<OneApp> with WidgetsBindingObserver {
  DoorStore? _store;

  /// made-up oracles, while somebody looks around without a Mac
  DemoStore? _demo;
  LentKeep? _lent;
  bool _isReady = false;

  /// the Mac on the screen, or the one that is to be paired again
  Pairing? _mac;

  /// Every server this device knows, in an order that stays: a switch does not move them about. And whether one more is being added.
  List<Pairing> _servers = const [];
  bool _isAdding = false;

  /// the key of a Mac that was left is being taken out of this device, or would not go
  bool _isForgetting = false, _isStuck = false;

  /// null: as the system has it
  Lang? _lang;
  ThemeMode _theme = ThemeMode.system;

  /// how the window is set up. What was written of it last, here and with the Mac
  final _look = ListLook();
  String _looked = '', _folded = '';

  @override
  void initState() {
    super.initState();
    _look.addListener(_keepLook);
    WidgetsBinding.instance.addObserver(this);
    _speak();
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store?.dispose();
    _demo?.dispose();
    _look.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    setState(_speak);
    _retell();
  }

  /// A chat counts as read only while somebody can see it: on a desktop another window may stand before this one.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _store?.isFront = state == AppLifecycleState.resumed;

  /// Every sentence is read anew, also by what is const, and the person stays where they are.
  void _retell() {
    void tell(Element e) {
      e.markNeedsBuild();
      e.visitChildren(tell);
    }

    (context as Element).visitChildren(tell);
  }

  void _speak() => lang = _lang ?? (WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'th' ? Lang.th : Lang.en);

  Future<void> _start() async {
    try {
      if (await widget.looks.read('look.json') case final s?) {
        final j = jsonDecode(s) as Map<String, dynamic>;
        _lang = Lang.values.where((l) => l.name == j['lang']).firstOrNull;
        _theme = ThemeMode.values.where((t) => t.name == j['theme']).firstOrNull ?? ThemeMode.system;
        _look.read(j);
        _looked = s;
      }
    } catch (_) {
      // (as the system has it, then)
    }
    await widget.stands?.call();
    Pairing? p;
    if (await widget.looks.read(_left) case final at?) {
      // this Mac was left, and its key would not go: nobody connects with it again. (The app before this one knew one Mac, and wrote only 'yes')
      _leftAt = at == 'yes' ? null : Uri.tryParse(at);
      await _clearWords(_leftAt);
      await _forget();
    }
    if (!_isStuck) {
      try {
        p = await widget.vault.read();
        _servers = _inOrder(await widget.vault.all());
      } on VaultTrouble {
        // it has to be paired again: the page for it stands there
      }
    }
    if (!mounted) return;
    setState(() {
      _speak();
      if (p != null) _enter(p);
      _isReady = true;
    });
  }

  static List<Pairing> _inOrder(List<Pairing> all) => [...all]..sort((a, b) => '${a.name} ${a.address}'.compareTo('${b.name} ${b.address}'));

  void _enter(Pairing p) {
    _mac = p;
    _isAdding = false;
    final own = _lent = LentKeep(widget.keep.of(p.address));
    _store = DoorStore(
      door: p.kind == ServerKind.purr ? PurrDoor(p.address, p.key, keep: own) : DoorClient(p.address, p.key),
      keep: own,
    );
    if (widget.opens case final id?) _store!.open = id;
    _look.turned = {};
    _folded = '';
    _unfold(_lent!);
  }

  /// What is folded in the tree names oracles of this Mac: it lies with the rest that is known of it, and goes with it.
  Future<void> _unfold(Keep own) async {
    final s = await own.read(_folds);
    if (s == null || !mounted || own != _lent) return;
    try {
      final all = (jsonDecode(s) as List).whereType<String>();
      _folded = s;
      _look.change(() => _look.turned.addAll(all));
    } catch (_) {
      // (everything as it is by itself, then)
    }
  }

  static const _folds = 'folds';

  Future<void> _paired(Pairing p) async {
    // (one that was left and whose key would not go goes now)
    await _writing;
    final stuck = _isStuck ? _leftAt ?? (await widget.vault.read())?.address : null;
    await widget.vault.write(p, instead: stuck);
    await widget.looks.write(_left, '');
    final all = _inOrder(await widget.vault.all());
    if (!mounted) return;
    setState(() {
      _isStuck = false;
      _servers = all;
      _enter(p);
    });
  }

  /// Another of the servers this device knows: one press, and back with one more. What was written here stays for when one comes back.
  void _switch(Pairing p) {
    if (_store == null || p.address == _mac?.address) return;
    setState(() {
      _close();
      _enter(p);
    });
    // (where it cannot be kept, only the next start begins with the other one)
    unawaited(_stands(p));
  }

  Future<void> _writing = Future.value();

  /// The one on the screen stands first in the vault, one write after the other.
  Future<void> _stands(Pairing p) => _writing = _writing.then((_) async {
    try {
      if ((await widget.vault.read())?.address != p.address) await widget.vault.write(p);
    } on VaultTrouble {
      // (the vault stays as it was)
    }
  });

  void _add() => setState(() {
    _close();
    _isAdding = true;
  });

  /// The store writes what it has, and after that nothing more.
  void _close() {
    _store?.dispose();
    _lent?.isBack = true;
    _store = _lent = null;
  }

  void _lookAround() => setState(() => _demo = DemoStore());

  void _leaveDemo() {
    final d = _demo;
    setState(() => _demo = null);
    // (its screens let go of it first)
    WidgetsBinding.instance.addPostFrameCallback((_) => d?.dispose());
  }

  /// The Mac has another key now. What was written here stays for it, and so does the old key: there is a way back without a new one.
  void _pairAgain() => setState(_close);

  /// in [OneApp.looks]: a Mac was left, and its key may still be here
  static const _left = 'left';
  Uri? _leftAt;

  Future<void> _leave() async {
    final left = _leftAt = _mac?.address;
    setState(() {
      _close();
      _mac = null;
      _isForgetting = true;
    });
    // (a switch a moment ago may still be writing there)
    await _writing;
    await widget.looks.write(_left, left == null ? 'yes' : '$left');
    // what was said there does not stay here either, whatever becomes of the key
    await _clearWords(left);
    await _forgetAndGoOn();
  }

  Future<void> _forgetAndGoOn() async {
    await _forget();
    if (_isStuck) return;
    // the next one this device knows, if there is one
    Pairing? next;
    try {
      next = await widget.vault.read();
      _servers = _inOrder(await widget.vault.all());
    } on VaultTrouble {
      // (the first page stands there)
    }
    if (mounted && next != null && _store == null) setState(() => _enter(next!));
  }

  /// The words of the one that is left. Those of the others stay.
  Future<void> _clearWords(Uri? at) async {
    List<Pairing>? all;
    try {
      all = await widget.vault.all();
    } on VaultTrouble {
      // (there may be others: only its own go)
    }
    final it = at ?? all?.firstOrNull?.address, isAlone = all != null && all.every((p) => p.address == it);
    it == null || isAlone ? await widget.keep.clear() : await widget.keep.of(it).clear();
  }

  /// Takes the key out of this device. Where that fails the page says so: nobody may think that it is gone.
  Future<void> _forget() async {
    if (mounted) setState(() => _isForgetting = true);
    var isGone = false;
    try {
      await widget.vault.clear(_leftAt);
      isGone = true;
      await widget.looks.write(_left, '');
    } catch (_) {
      // (said on the page)
    }
    if (!mounted) return;
    setState(() {
      _isForgetting = false;
      _isStuck = !isGone;
    });
  }

  void _keepLook() {
    final look = jsonEncode({'lang': ?_lang?.name, 'theme': _theme.name, ..._look.toJson()}), folds = _look.turned.isEmpty ? '' : jsonEncode([..._look.turned]);
    if (look != _looked) widget.looks.write('look.json', _looked = look);
    if (folds != _folded) _lent?.write(_folds, _folded = folds);
  }

  @override
  Widget build(BuildContext context) {
    final demo = _demo;
    final Store? store = demo ?? _store;
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      themeMode: _theme,
      builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 2, child: child!),
      home: !_isReady
          ? Scaffold(
              body: widget.stands == null
                  ? null
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          L(
                            'กำลังเปิดที่เก็บรหัสของเครื่อง ถ้ามีกล่องถามรหัสขึ้นมา ให้ใส่รหัสเข้าเครื่องนี้',
                            'Opening the keyring. If a window asks for a password, it is the one you log in to this computer with.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
            )
          : store == null
          ? _isForgetting
                ? Scaffold(body: Center(child: Text(L('กำลังลบรหัสออกจากเครื่องนี้…', 'Removing the key from this device…'))))
                : ConnectPage(
                    onPaired: _paired,
                    again: _isAdding ? null : _mac?.address,
                    kind: _isAdding ? (_mac?.kind == ServerKind.one ? ServerKind.purr : ServerKind.one) : _mac?.kind ?? ServerKind.one,
                    onBack: switch (_mac) {
                      final p? => () => setState(() => _enter(p)),
                      _ => null,
                    },
                    onForget: _isStuck ? _forgetAndGoOn : null,
                    onLookAround: _mac == null ? _lookAround : null,
                  )
          : _inside(
              Home(
                key: ValueKey(demo == null ? '${_mac?.address}' : 'demo'),
                servers: demo == null ? _servers : const [],
                server: demo == null ? _mac : null,
                onSwitch: _switch,
                onAdd: demo == null ? _add : null,
                store: store,
                onDisconnect: demo == null ? _leave : _leaveDemo,
                onPairAgain: demo == null ? _pairAgain : null,
                look: _look,
                language: _lang,
                theme: _theme,
                onLang: (l) {
                  setState(() {
                    _lang = l;
                    _speak();
                  });
                  _retell();
                  _keepLook();
                },
                onTheme: (t) {
                  setState(() => _theme = t);
                  _keepLook();
                },
                chat: (context, id, ways) => ChatPage(
                  key: ValueKey(id),
                  store: store,
                  id: id,
                  onBack: ways.onBack,
                  onPick: (c) => pickInto(context, c),
                  onDetails: ways.onDetails,
                  hasDetails: ways.hasDetails,
                  onPage: ways.onPage,
                ),
              ),
            ),
    );
  }

  Widget _inside(Home one) {
    final Widget page = widget.isDesk ? DeskPage(key: one.key, one: one) : one;
    return _demo == null ? page : _Example(onEnd: _leaveDemo, child: page);
  }
}

/// Over everything while the oracles are made up: nobody may take them for real ones.
class _Example extends StatelessWidget {
  const _Example({required this.onEnd, required this.child});
  final VoidCallback onEnd;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    return Column(
      children: [
        Material(
          color: c.surfaceContainerHigh,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: Row(
                children: [
                  Expanded(child: Text(L('ตัวอย่าง ไม่มีอะไรเป็นของจริง', 'An example: nothing here is real'), style: t.textTheme.bodyMedium)),
                  TextButton(onPressed: onEnd, child: Text(L('ต่อกับ Mac', 'Connect a Mac'))),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
        ),
      ],
    );
  }
}
