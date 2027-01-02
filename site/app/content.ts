import { both, type Both, type Menu } from '@oracle-one/kit'

export const repo = 'https://github.com/nat-build-with-oracle/oc-next-flutter'
export const releases = `${repo}/releases`
export const macApp = 'https://github.com/nat-build-with-oracle/oc-next/releases'

/** What is being made, and where that can be read. Only what the page offers as a file stands here without [soon]. */
export const making = { web: 'https://github.com/nat-build-with-oracle/oc-next-flutter/issues/24', tv: 'https://github.com/nat-build-with-oracle/oc-next-flutter/issues/25' }
const same = (name: string) => both(name, name)

export const menu: Menu = {
  home: { to: './', words: both('Oracle One Flutter', 'Oracle One Flutter') },
  items: [
    { to: '#travel', words: both('How it works', 'ทำงานยังไง') },
    { to: '#inside', words: both('What it does', 'ทำอะไรได้') },
    { to: '#key', words: both('Your key', 'กุญแจของคุณ') },
    { to: '#devices', words: both('Devices', 'ใช้บนเครื่องไหน') },
    { to: '#connect', words: both('Connect', 'เริ่มใช้') },
    {
      to: '#download', words: both('Download', 'ดาวน์โหลด'), panel: [
        { words: both('Computers', 'คอมพิวเตอร์'), sign: 'computer', items: [{ name: same('Mac'), to: '#get-mac' }, { name: same('Windows'), to: '#get-windows' }, { name: same('Linux'), to: '#get-linux' }] },
        { words: both('Phones and tablets', 'มือถือและแท็บเล็ต'), sign: 'phone', items: [{ name: same('Android'), to: '#get-android' }, { name: both('iPhone and iPad', 'iPhone และ iPad'), to: '#get-iphone', soon: true }] },
        { words: both('Browsers', 'เบราว์เซอร์'), sign: 'browser', items: ['Chrome', 'Edge', 'Firefox', 'Safari'].map(n => ({ name: same(n), to: making.web, soon: true })) },
        { words: both('Television', 'ทีวี'), sign: 'tv', items: [{ name: same('Android TV'), to: '#get-android' }, { name: same('Fire TV'), to: making.tv, soon: true }] },
      ],
    },
  ],
  source: { to: repo, words: both('Source code', 'ซอร์สโค้ด') },
}

export const words = {
  title: both('Oracle One Flutter: every oracle, on every computer, in one place', 'Oracle One Flutter: oracle ทุกตัว ทุกเครื่อง ในที่เดียว'),
  about: both(
    'Read along and write to your Claude Code and Codex sessions from iPhone, iPad, Android, Mac, Windows and Linux. Free and open source.',
    'อ่านและคุยกับ Claude Code และ Codex ของคุณได้จาก iPhone, iPad, Android, Mac, Windows และ Linux ใช้ฟรีและเป็นโอเพนซอร์ส',
  ),
  /** a line may break only at | : Thai has no spaces to break at */
  h1: both('Every oracle,|every computer,|one place', 'oracle ทุกตัว|ทุกเครื่อง|ในที่เดียว'),
  cardNote: both('iPhone · iPad · Android · Mac · Windows · Linux', 'iPhone · iPad · Android · Mac · Windows · Linux'),
  cardAlt: both('Oracle One Flutter: every oracle, on every computer, in one place, with a cat and a robot cat who talk', 'Oracle One Flutter: oracle ทุกตัว ทุกเครื่อง ในที่เดียว กับแมวและหุ่นยนต์แมวที่กำลังคุยกัน'),
  lead: both(
    'Your Claude Code and Codex sessions keep working on your computers. Oracle One Flutter lets you read along, answer and write to them from the device in your hand.',
    'Claude Code และ Codex ทำงานอยู่บนคอมของคุณ Oracle One Flutter ให้คุณตามอ่าน ตอบ และสั่งงานได้จากเครื่องที่อยู่ในมือ',
  ),
  start: both('Download', 'ดาวน์โหลด'),
  need: both('You need a Mac with Apple silicon and macOS 26 or later, with Oracle One, herdr and Tailscale on it.', 'ต้องมี Mac ชิป Apple, macOS 26 ขึ้นไป ที่ลง Oracle One, herdr และ Tailscale ไว้'),
  noPhone: both('No file for iPhone and iPad yet: build it yourself.', 'iPhone และ iPad ยังไม่มีไฟล์ให้โหลด ต้อง build เอง'),
  how: both('How to connect', 'ดูวิธีต่อ'),
  heroAlt: both('Oracle One Flutter on a Mac: the list of oracles beside an open chat with River', 'Oracle One Flutter บน Mac: รายชื่อ oracle อยู่ข้างแชตที่เปิดกับ River'),
  heroPhoneAlt: both('The same list on an iPhone', 'รายชื่อเดียวกันบน iPhone'),

  travel: both('One message, and where it goes', 'หนึ่งข้อความ เดินทางไปไหน'),
  travelLead: both(
    'The app is a window. Your oracles stay on their own computers and go on working when you close it.',
    'แอปเป็นแค่หน้าต่าง oracle อยู่บนคอมของมันเอง ปิดแอปไปงานก็ไม่หยุด',
  ),
  lost: both('It never gives an order twice', 'เน็ตหลุด ก็ไม่สั่งซ้ำ'),
  lostLead: both(
    'You write "push it", and the line breaks. Did it arrive? On your phone both cases look the same.',
    'พิมพ์ว่า "push ได้เลย" แล้วเน็ตหลุดพอดี ข้อความถึงหรือยัง? มองจากมือถือ สองแบบนี้เหมือนกันทุกอย่าง',
  ),
  inside: both('More than reading along', 'ทำได้มากกว่าตามอ่าน'),
  insideLead: both('Each line ends at the real place in the app.', 'ปลายเส้นคือจุดจริงในแอป'),
  key: both('Your key is not in any message', 'กุญแจไม่อยู่ในข้อความไหนเลย'),
  keyLead: both(
    'It crosses over once, when you connect. After that the app sends only seals made with it. The whole trick is one short file, and you can read it here.',
    'กุญแจข้ามเครื่องครั้งเดียวตอนจับคู่ หลังจากนั้นแอปส่งแค่ตราที่คำนวณจากกุญแจ ทั้งเรื่องอยู่ในไฟล์สั้น ๆ ไฟล์เดียว อ่านตรงนี้ได้เลย',
  ),
  devices: both('One code, six screens', 'โค้ดชุดเดียว หกจอ'),
  devicesLead: both('Written once in Flutter. Real pictures of the app, taken with made-up oracles.', 'เขียนครั้งเดียวด้วย Flutter รูปทั้งหมดถ่ายจากแอปจริง ใช้ oracle สมมติ'),
  connect: both('Five steps, once', 'ห้าขั้น ทำครั้งเดียว'),
  connectLead: both('This app is a client. It needs a Mac with Apple silicon and macOS 26 or later that runs the original Oracle One.', 'แอปนี้เป็นตัวลูก ต้องมี Mac ชิป Apple, macOS 26 ขึ้นไป ที่ลง Oracle One ตัวหลัก'),
  download: both('Try the first files', 'ลองรุ่นแรกได้เลย'),
  downloadLead: both(
    'It is new. One Flutter is in Google Play, except in Europe; the rest are files. It was tested with made-up oracles on every system, and with a real Mac from Linux and Android so far. What you write goes to your real oracles.',
    'แอปยังใหม่ One Flutter อยู่ใน Google Play แล้ว ยกเว้นในยุโรป ที่เหลือโหลดเป็นไฟล์ ทดสอบกับ oracle สมมติครบทุกระบบ ส่วน Mac จริงลองต่อจาก Linux และ Android แล้ว ข้อความที่คุณส่งจะไปถึง oracle จริงของคุณ',
  ),
  build: both('How to build it', 'วิธี build'),
  setup: both('Let an AI set it up', 'ให้ AI ติดตั้งให้'),
  setupLead: both(
    'Copy all of this into Claude Code or Codex on the device that shall have the app. It goes with you step by step, and talks in your language.',
    'คัดลอกทั้งหมดนี้ไปวางใน Claude Code หรือ Codex บนเครื่องที่อยากใช้แอป แล้วมันจะพาทำทีละขั้นเป็นภาษาไทย',
  ),
  copy: both('Copy all of it', 'คัดลอกทั้งหมด'),
  copied: both('Copied', 'คัดลอกแล้ว'),
  privacy: both('Privacy policy', 'นโยบายความเป็นส่วนตัว'),
  privacyLead: both(
    'Oracle One Flutter and Oracle Desk Flutter talk to your own Mac, or to a purrclaws server of your own. We run no server for them, and we get nothing of what you write.',
    'Oracle One Flutter และ Oracle Desk Flutter คุยกับ Mac หรือเซิร์ฟเวอร์ purrclaws ของคุณเอง เราไม่มีเซิร์ฟเวอร์ และไม่ได้รับสิ่งที่คุณเขียนเลย',
  ),
  foot: both('Oracle One Flutter, by Nat and his oracles. MIT licence.', 'Oracle One Flutter โดย Nat และเหล่า oracle สัญญาอนุญาต MIT'),
}

/** One head and its words, in the order of the page. What stands here has to be true of the app: see the manifest, lib/state and lib/door. */
export const privacy = [
  {
    head: both('What the app keeps on your device', 'แอปเก็บอะไรไว้ในเครื่องคุณ'),
    text: both(
      'The address and the key of each Mac and purrclaws server you connect, in the keystore of the system. Beside it the list as it was last, your drafts, messages that did not go out yet, and how you set up the app. None of it goes into a backup on Android. "Disconnect" in the settings deletes the key and all of the rest for the one you are connected with. Others you connected stay, and so does the look of the app. So does removing the app on Android.',
      'ที่อยู่และกุญแจของ Mac และ purrclaws ที่คุณต่อไว้ อยู่ในที่เก็บกุญแจของระบบ นอกจากนั้นมีรายชื่อล่าสุด ข้อความที่ร่างไว้ ข้อความที่ยังไม่ได้ส่ง และการตั้งค่าหน้าตาแอป บน Android ไม่มีอะไรถูกสำรองขึ้นคลาวด์ กด "เลิกเชื่อมต่อ" ในตั้งค่า กุญแจและข้อมูลทั้งหมดของเครื่องที่ต่ออยู่จะถูกลบ เครื่องอื่นที่ต่อไว้กับการตั้งค่าหน้าตายังอยู่ ลบแอปบน Android ก็ลบทั้งหมด',
    ),
  },
  {
    head: both('What leaves your device', 'อะไรออกจากเครื่องคุณ'),
    text: both(
      'Your messages, answers, and the pictures and files you choose go to the Mac or purrclaws server you are connected with, over https, and nowhere else. The key of a Mac is never sent. The key of a purrclaws server goes to that server with every request. What happens there, and which AI service your oracles use, is up to how you set it up.',
      'ข้อความ คำตอบ รูปและไฟล์ที่คุณเลือก ส่งไปที่ Mac หรือ purrclaws ที่คุณต่ออยู่ ผ่าน https และไม่ส่งไปที่อื่น กุญแจของ Mac ไม่เคยถูกส่งออกไป ส่วนกุญแจของ purrclaws ส่งไปที่ purrclaws นั้นทุกครั้งที่ถาม หลังจากนั้นขึ้นกับว่าคุณตั้งค่าเครื่องนั้นไว้อย่างไร และ oracle บนนั้นใช้บริการ AI เจ้าไหน',
    ),
  },
  {
    head: both('Camera', 'กล้อง'),
    text: both(
      'The camera only reads the code of Oracle One or purrclaws. It is read on your device, and no picture is kept. You can use a link instead of the camera.',
      'กล้องใช้อ่าน QR ของ Oracle One หรือ purrclaws เท่านั้น อ่านในเครื่องของคุณ และไม่เก็บภาพไว้ จะใช้ลิงก์แทนกล้องก็ได้',
    ),
  },
  {
    head: both('What Google gets on Android', 'Google ได้อะไรบน Android'),
    text: both(
      'The reader for the code is ML Kit by Google. It sends Google diagnostics: the model of the device and the version of Android, the name and version of the app, an identifier of this installation, and how fast and how often it read. Not the picture, not the code, not your messages.',
      'ตัวอ่าน QR คือ ML Kit ของ Google มันส่งข้อมูลวินิจฉัยให้ Google ได้แก่ รุ่นเครื่องและรุ่น Android ชื่อและรุ่นของแอป รหัสของการติดตั้งครั้งนี้ และความเร็วกับจำนวนครั้งที่อ่าน ไม่มีภาพ ไม่มีรหัสใน QR และไม่มีข้อความของคุณ',
    ),
    more: { to: 'https://developers.google.com/ml-kit/android-data-disclosure', words: both('What ML Kit collects, by Google', 'ML Kit เก็บอะไร โดย Google') },
  },
  {
    head: both('What there is not', 'สิ่งที่ไม่มี'),
    text: both(
      'No account with us, no advertising, no analytics of our own, and nothing is sold. "Look around without a Mac" shows made-up oracles: what you write there stays in memory, and is gone when you leave.',
      'ไม่ต้องสมัครบัญชีกับเรา ไม่มีโฆษณา เราไม่เก็บสถิติการใช้งาน และไม่ขายข้อมูล ส่วน "ลองดูก่อน ไม่ต้องมี Mac" ใช้ oracle สมมติ สิ่งที่คุณพิมพ์อยู่ในหน่วยความจำ และหายไปเมื่อออก',
    ),
  },
  {
    head: both('Children', 'เด็ก'),
    text: both('The apps are made for people who work with coding agents, not for children.', 'แอปนี้ทำให้คนที่ทำงานกับ coding agent ไม่ได้ทำสำหรับเด็ก'),
  },
  {
    head: both('Questions', 'มีคำถาม'),
    text: both('The code is open, so all of this can be checked. Ask in the issues. They are public: write no keys there. Last changed on 2 January 2027.', 'โค้ดเปิดอยู่ ตรวจทุกข้อได้ ถามได้ใน issues ซึ่งเป็นที่สาธารณะ อย่าเขียนกุญแจลงไป แก้ล่าสุดวันที่ 2 มกราคม 2027'),
    more: { to: `${repo}/issues`, words: both('Issues', 'เปิด issues') },
  },
] as { head: Both; text: Both; more?: { to: string; words: Both } }[]

/** lib/door/seal.dart, as it is: a test holds them against the file. */
export const sealLines = [
  { n: 9, text: 'abstract final class DoorSeal {' },
  { n: 10, text: "  static String proof(String key, {required String word, required String nonce}) => _mac(key, ['door', word, nonce]);" },
  { n: 13, text: '  static String seal(String key, {required String word, required String method, required String path, required String body}) =>' },
  { n: 14, text: "      _mac(key, ['ask', word, method, path, body]);" },
  { n: 21, text: "  static String _mac(String key, List<String> said) => Hmac(sha256, utf8.encode(key)).convert(utf8.encode(said.join('\\n'))).toString();" },
  { n: 22, text: '}' },
]
