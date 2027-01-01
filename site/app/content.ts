import { both, type Menu } from '@oracle-one/kit'

export const repo = 'https://github.com/nat-build-with-oracle/oc-next-flutter'
export const releases = `${repo}/releases`
export const macApp = 'https://github.com/nat-build-with-oracle/oc-next'

export const menu: Menu = {
  home: { to: './', words: both('Oracle One Flutter', 'Oracle One Flutter') },
  items: [
    { to: '#devices', words: both('Devices', 'ใช้บนเครื่องไหน') },
    { to: '#inside', words: both('What it does', 'ทำอะไรได้') },
    { to: '#key', words: both('Your key', 'กุญแจของคุณ') },
    { to: '#connect', words: both('Connect', 'เริ่มใช้') },
    { to: '#download', words: both('Download', 'ดาวน์โหลด') },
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
  h1: both('Every oracle,|on every computer,|in one place', 'oracle ทุกตัว|ทุกเครื่อง|ในที่เดียว'),
  cardNote: both('iPhone · iPad · Android · Mac · Windows · Linux', 'iPhone · iPad · Android · Mac · Windows · Linux'),
  cardAlt: both('Oracle One Flutter: every oracle, on every computer, in one place, beside its list on a phone', 'Oracle One Flutter: oracle ทุกตัว ทุกเครื่อง ในที่เดียว ข้างรายชื่อบนมือถือ'),
  lead: both(
    'Your Claude Code and Codex sessions keep working on your computers. Oracle One Flutter lets you read along, answer and write to them from the device in your hand.',
    'Claude Code และ Codex ทำงานอยู่บนคอมของคุณ Oracle One Flutter ให้คุณตามอ่าน ตอบ และสั่งงานได้จากเครื่องที่อยู่ในมือ',
  ),
  start: both('Download', 'ดาวน์โหลด'),
  heroAlt: both('Oracle One Flutter on a Mac: the list of oracles beside an open chat with River', 'Oracle One Flutter บน Mac: รายชื่อ oracle อยู่ข้างแชตที่เปิดกับ River'),
  heroPhoneAlt: both('The same list on an iPhone', 'รายชื่อเดียวกันบน iPhone'),

  glance: both('You see at once who needs you', 'เห็นทันทีว่าใครรอคุณอยู่'),
  glanceLead: both(
    'A turning ring means it works. An orange dot means it waits for your answer, and it stands on top. Free needs no mark.',
    'วงแหวนหมุนคือกำลังทำงาน จุดส้มคือรอคำตอบจากคุณ และจะขึ้นมาอยู่บนสุด ส่วนคนที่ว่างไม่ต้องมีเครื่องหมายอะไร',
  ),

  devices: both('The same app on all of them', 'แอปเดียวกันบนทุกเครื่อง'),
  devicesLead: both('One code base in Flutter. These are real pictures of it, taken with made-up oracles.', 'โค้ดชุดเดียว เขียนด้วย Flutter รูปทั้งหมดถ่ายจากแอปจริง ใช้ oracle สมมติ'),

  inside: both('More than reading along', 'ทำได้มากกว่าตามอ่าน'),
  key: both('Your key is never sent', 'กุญแจของคุณไม่ถูกส่งออกไปไหน'),
  keyLead: both(
    'The app does not log in to your computers. It asks the Oracle One on your Mac, over your own Tailscale network.',
    'แอปไม่ได้ล็อกอินเข้าคอมของคุณ มันถาม Oracle One บน Mac ผ่านเครือข่าย Tailscale ของคุณเอง',
  ),
  connect: both('Three steps, once', 'สามขั้น ทำครั้งเดียว'),
  connectLead: both('This app is a client: you need a Mac with the original Oracle One, and Tailscale on both devices.', 'แอปนี้เป็นตัวลูก ต้องมี Mac ที่ลง Oracle One ตัวหลัก และเปิด Tailscale ทั้งสองเครื่อง'),
  download: both('Try the first files', 'ลองรุ่นแรกได้เลย'),
  downloadLead: both(
    'It is new: it was tested with made-up oracles on simulators and test machines, and is in no store yet. What you write goes to your real oracles.',
    'แอปยังใหม่ ทดสอบกับ oracle สมมติบนเครื่องจำลองและเครื่องทดสอบ และยังไม่มีใน store ข้อความที่คุณส่งจะไปถึง oracle จริงของคุณ',
  ),
  build: both('How to build it', 'วิธี build'),
  foot: both('Oracle One Flutter, by Nat and his oracles. MIT licence.', 'Oracle One Flutter โดย Nat และเหล่า oracle สัญญาอนุญาต MIT'),
}
