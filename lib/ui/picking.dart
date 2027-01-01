import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker;

import '../door/door_client.dart' show DoorClient, throwAway;
import '../state/store.dart';
import '../words.dart';
import 'parts.dart';
import 'theme.dart';

// What the + of the text field offers: OracleKit/Touch/Attach.swift in oc-next.

enum _From { photos, files }

/// A file that is larger than this stays where it lies, and goes to the Mac from there: a phone has no memory for a film.
const _small = 8 << 20;

/// Nothing could be picked, and why, in words for a person.
class PickTrouble implements Exception {
  const PickTrouble(this.words);
  final String words;
}

/// The button that was pressed last, on the screen: the choice opens over it.
Rect? pickedAt;

bool get _isPhone => defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;

/// Asks where from, lets the person pick, and puts all of it into the text field of this chat, whatever is open by then. What goes wrong is
/// thrown, for the composer to say.
Future<void> pickInto(BuildContext context, Conversation c) async {
  final from = await _ask(context);
  if (from == null) return;
  final List<XFile> all;
  try {
    all = switch (from) {
      _From.photos when _isPhone => await ImagePicker().pickMultipleMedia(
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 88,
        // (with it an iPhone asks for the whole library first; where a photo was taken stays with the person, too)
        requestFullMetadata: false,
      ),
      _From.photos => await openFiles(acceptedTypeGroups: [_media]),
      _From.files => await openFiles(),
    };
  } catch (_) {
    throw from == _From.photos
        ? PickTrouble(L('เพิ่มรูปไม่ได้ ดูว่าแอปนี้ได้รับอนุญาตให้ดูรูป', 'No picture was added. Check that this app may see your pictures.'))
        : _unopened;
  }
  await putInto(c, all, isCopy: _isPhone);
}

PickTrouble get _unopened => PickTrouble(L('เปิดไฟล์นั้นไม่ได้ ลองเลือกอีกครั้ง', 'That file could not be opened. Pick it again.'));

/// All of them or none: what is said about a failure is true then. [isCopy]: the system made them for this app alone.
@visibleForTesting
Future<void> putInto(Conversation c, List<XFile> all, {required bool isCopy}) async {
  final adds = <VoidCallback>[];
  try {
    for (final f in all) {
      // (a phone that could not say where it lies gives no name, either)
      final name = f.name.isEmpty ? 'file' : f.name.replaceFirst(_made, 'photo.'),
          isPicture = _picture.hasMatch(name),
          size = f.path.isEmpty ? 0 : await File(f.path).length();
      // (said here: the next file would take the words of the chat away again)
      if (size > DoorClient.big) throw PickTrouble(L('$name ใหญ่กว่า 2 GB ส่งไม่ได้', '$name is larger than 2 GB, and cannot be sent.'));
      if (size > _small) {
        adds.add(() => c.addPath(name, f.path, size, isPicture: isPicture, isCopy: isCopy));
      } else {
        final bytes = await f.readAsBytes();
        if (bytes.isEmpty) throw PickTrouble(L('$name ว่างเปล่า ไม่มีอะไรให้ส่ง', '$name is empty: there is nothing to send.'));
        adds.add(() {
          c.addFile(name, bytes, isPicture: isPicture);
          // all of it is here: the copy of the system would only fill the phone
          if (isCopy && f.path.isNotEmpty) throwAway(f.path);
        });
      }
    }
  } on FileSystemException {
    throw _unopened;
  }
  for (final add in adds) {
    add();
  }
}

final _picture = RegExp(r'\.(png|jpe?g|gif|webp|heic)$', caseSensitive: false);

/// what the picker of an iPhone calls a photo
final _made = RegExp(r'^image_picker_[-0-9A-Fa-f]+\.');

const _media = XTypeGroup(
  extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'mov', 'mp4', 'm4v', 'webm', 'mkv', 'avi'],
  mimeTypes: ['image/*', 'video/*'],
  uniformTypeIdentifiers: ['public.image', 'public.movie'],
);

Future<_From?> _ask(BuildContext context) {
  final t = T.of(context), over = Navigator.of(context, rootNavigator: true), box = over.overlay!.context.findRenderObject()! as RenderBox;
  final tall = max(48.0, MediaQuery.textScalerOf(context).scale(Role.body.size) * Role.body.thai / Role.body.size + 12);
  PopupMenuItem<_From> item(_From from, IconData icon, String words) => PopupMenuItem(
    value: from,
    height: tall,
    child: Row(
      children: [
        Sign(icon, 20, color: t.text),
        const SizedBox(width: 12),
        Flexible(child: Txt(words, Role.body)),
      ],
    ),
  );
  // it opens upwards: under the button there is no room, or a keyboard
  final at = pickedAt ?? Rect.fromLTWH(16, box.size.height - 60, 44, 44), top = box.globalToLocal(at.topLeft).dy - 2 * tall - 24;
  return showMenu(
    context: over.context,
    position: RelativeRect.fromRect(Offset(box.globalToLocal(at.topLeft).dx, max(0, top)) & Size.zero, Offset.zero & box.size),
    color: t.sheet,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(T.small)),
    items: [
      item(_From.photos, Icons.photo_library_outlined, L('รูปและวิดีโอ', 'Photos and videos')),
      item(_From.files, Icons.folder_outlined, L('ไฟล์', 'Files')),
    ],
  );
}
