import 'package:flutter/material.dart';

import '../words.dart';

/// What the app does with data, in the app itself: a store asks for it. The words are those of the page on the web (site/app/content.ts), and a
/// test holds the two together.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  static const onTheWeb = 'https://nat-build-with-oracle.github.io/oc-next-flutter/privacy/';

  static String get title => L('นโยบายความเป็นส่วนตัว', 'Privacy policy');

  /// (over whatever lies there, a form too)
  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const PrivacyPage()));

  static String get lead => L(
    'Oracle One Flutter และ Oracle Desk Flutter คุยกับ Mac หรือเซิร์ฟเวอร์ purrclaws ของคุณเอง เราไม่มีเซิร์ฟเวอร์ และไม่ได้รับสิ่งที่คุณเขียนเลย',
    'Oracle One Flutter and Oracle Desk Flutter talk to your own Mac, or to a purrclaws server of your own. We run no server for them, and we get nothing of what you write.',
  );

  static List<({String head, String text, String? more})> get parts => [
    (
      head: L('แอปเก็บอะไรไว้ในเครื่องคุณ', 'What the app keeps on your device'),
      text: L(
        'ที่อยู่และกุญแจของ Mac และ purrclaws ที่คุณต่อไว้ อยู่ในที่เก็บกุญแจของระบบ นอกจากนั้นมีรายชื่อล่าสุด ข้อความที่ร่างไว้ ข้อความที่ยังไม่ได้ส่ง และการตั้งค่าหน้าตาแอป บน Android ไม่มีอะไรถูกสำรองขึ้นคลาวด์ กด "เลิกเชื่อมต่อ" ในตั้งค่า กุญแจและข้อมูลทั้งหมดของเครื่องที่ต่ออยู่จะถูกลบ เครื่องอื่นที่ต่อไว้กับการตั้งค่าหน้าตายังอยู่ ลบแอปบน Android ก็ลบทั้งหมด',
        'The address and the key of each Mac and purrclaws server you connect, in the keystore of the system. Beside it the list as it was last, your drafts, messages that did not go out yet, and how you set up the app. None of it goes into a backup on Android. "Disconnect" in the settings deletes the key and all of the rest for the one you are connected with. Others you connected stay, and so does the look of the app. So does removing the app on Android.',
      ),
      more: null,
    ),
    (
      head: L('อะไรออกจากเครื่องคุณ', 'What leaves your device'),
      text: L(
        'ข้อความ คำตอบ รูปและไฟล์ที่คุณเลือก ส่งไปที่ Mac หรือ purrclaws ที่คุณต่ออยู่ ผ่าน https และไม่ส่งไปที่อื่น กุญแจของ Mac ไม่เคยถูกส่งออกไป ส่วนกุญแจของ purrclaws ส่งไปที่ purrclaws นั้นทุกครั้งที่ถาม หลังจากนั้นขึ้นกับว่าคุณตั้งค่าเครื่องนั้นไว้อย่างไร และ oracle บนนั้นใช้บริการ AI เจ้าไหน',
        'Your messages, answers, and the pictures and files you choose go to the Mac or purrclaws server you are connected with, over https, and nowhere else. The key of a Mac is never sent. The key of a purrclaws server goes to that server with every request. What happens there, and which AI service your oracles use, is up to how you set it up.',
      ),
      more: null,
    ),
    (
      head: L('กล้อง', 'Camera'),
      text: L(
        'กล้องใช้อ่าน QR ของ Oracle One หรือ purrclaws เท่านั้น อ่านในเครื่องของคุณ และไม่เก็บภาพไว้ จะใช้ลิงก์แทนกล้องก็ได้',
        'The camera only reads the code of Oracle One or purrclaws. It is read on your device, and no picture is kept. You can use a link instead of the camera.',
      ),
      more: null,
    ),
    (
      head: L('Google ได้อะไรบน Android', 'What Google gets on Android'),
      text: L(
        'ตัวอ่าน QR คือ ML Kit ของ Google มันส่งข้อมูลวินิจฉัยให้ Google ได้แก่ รุ่นเครื่องและรุ่น Android ชื่อและรุ่นของแอป รหัสของการติดตั้งครั้งนี้ และความเร็วกับจำนวนครั้งที่อ่าน ไม่มีภาพ ไม่มีรหัสใน QR และไม่มีข้อความของคุณ',
        'The reader for the code is ML Kit by Google. It sends Google diagnostics: the model of the device and the version of Android, the name and version of the app, an identifier of this installation, and how fast and how often it read. Not the picture, not the code, not your messages.',
      ),
      more: 'https://developers.google.com/ml-kit/android-data-disclosure',
    ),
    (
      head: L('สิ่งที่ไม่มี', 'What there is not'),
      text: L(
        'ไม่ต้องสมัครบัญชีกับเรา ไม่มีโฆษณา เราไม่เก็บสถิติการใช้งาน และไม่ขายข้อมูล ส่วน "ลองดูก่อน ไม่ต้องมี Mac" ใช้ oracle สมมติ สิ่งที่คุณพิมพ์อยู่ในหน่วยความจำ และหายไปเมื่อออก',
        'No account with us, no advertising, no analytics of our own, and nothing is sold. "Look around without a Mac" shows made-up oracles: what you write there stays in memory, and is gone when you leave.',
      ),
      more: null,
    ),
    (
      head: L('เด็ก', 'Children'),
      text: L('แอปนี้ทำให้คนที่ทำงานกับ coding agent ไม่ได้ทำสำหรับเด็ก', 'The apps are made for people who work with coding agents, not for children.'),
      more: null,
    ),
    (
      head: L('มีคำถาม', 'Questions'),
      text: L(
        'โค้ดเปิดอยู่ ตรวจทุกข้อได้ ถามได้ใน issues ซึ่งเป็นที่สาธารณะ อย่าเขียนกุญแจลงไป แก้ล่าสุดวันที่ 2 มกราคม 2027',
        'The code is open, so all of this can be checked. Ask in the issues. They are public: write no keys there. Last changed on 2 January 2027.',
      ),
      more: 'https://github.com/nat-build-with-oracle/oc-next-flutter/issues',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, c = Theme.of(context).colorScheme;
    final link = t.bodyMedium?.copyWith(color: c.primary);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _reached(Text(lead, style: t.bodyLarge)),
                  for (final p in parts)
                    _reached(
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(p.head, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                            ),
                            const SizedBox(height: 6),
                            Text(p.text, style: t.bodyMedium),
                            if (p.more case final more?) SelectableText(more, style: link),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 28),
                  _reached(SelectableText(onTheWeb, style: link)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// With the arrows of a remote control one walks from part to part, and the page comes along.
  Widget _reached(Widget part) => Focus(child: part);
}
