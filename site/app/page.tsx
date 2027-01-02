import type { ReactNode } from 'react'
import { Code, Drop, Face, Friends, Pick, Pointed, Section, Shot, SiteShell, Steps, Travel, type Both, type Lang, type ShotProps } from '@oracle-one/kit'
import { making, menu, privacy, releases, repo, sealLines, words as w } from './content'
import { fileOf, play, type Release } from './files'

const sizes = { 'mac-question': [1400, 1383], mac: [1600, 1105], desk: [1600, 1105], iphone: [600, 1304], ipad: [1100, 1595], android: [600, 1333], windows: [1028, 721], linux: [1100, 760], ask: [600, 790], tree: [600, 1000], mission: [600, 1000], new: [600, 1000] } as const

/** What every page has around it. [at]: the way from a page under the first one back to it. */
function Frame({ lang, root, version, at = '', children }: { lang: Lang; root: string; version: string; at?: '' | 'setup/' | 'privacy/'; children: ReactNode }) {
  const L = (en: string, th: string) => (lang === 'th' ? th : en), up = at ? '../' : ''
  const ways = { ...menu, home: { ...menu.home, to: up || './' }, items: menu.items.map(m => ({ ...m, to: up + m.to, panel: m.panel?.map(g => ({ ...g, items: g.items.map(i => ({ ...i, to: i.to.startsWith('#') ? up + i.to : i.to })) })) })) }
  return (
    <SiteShell
      lang={lang} menu={ways} icon={`${root}img/icon.webp`}
      other={lang === 'en' ? { to: `${root}th/${at}`, words: 'ไทย' } : { to: `${root}${at}`, words: 'English' }}
      labels={{ menu: L('Menu', 'เมนู'), skip: L('Skip to content', 'ข้ามไปเนื้อหา'), dark: '', main: L('Main', 'เมนูหลัก'), foot: L('Foot of the page', 'ท้ายหน้า'), all: L('See every file', 'ดูไฟล์ทั้งหมด'), soon: L('in the making', 'กำลังทำ') }}
      foot={<><p>{w.foot[lang]}</p><p className="mt-2 text-sm">{version}</p></>}
    >{children}</SiteShell>
  )
}

/** The words for an AI, in a page that breaks its lines: on GitHub a phone shows a third of each. */
/** the same system on another processor: [how it is called, the end of its file] */
const others: Record<string, [string, string][]> = { Mac: [['Intel', 'macos-intel.zip']], Linux: [['ARM', 'linux-arm64.tar.gz']] }

export function SetupPage({ lang, root, version, box }: { lang: Lang; root: string; version: string; box: string }) {
  return (
    <Frame lang={lang} root={root} version={version} at="setup/">
      <section className="py-12 md:py-20"><div className="wrap">
        <h1 className="headline">{w.setup[lang]}</h1>
        <p className="mt-5 max-w-[56ch] text-lg text-quiet">{w.setupLead[lang]}</p>
        <p className="mt-8"><button type="button" className="btn btn-primary btn-lg" data-copy="#box" data-done={w.copied[lang]} aria-live="polite">{w.copy[lang]}</button></p>
        <pre id="box" className="for-ai mt-6">{box}</pre>
      </div></section>
    </Frame>
  )
}

export function PrivacyPage({ lang, root, version }: { lang: Lang; root: string; version: string }) {
  return (
    <Frame lang={lang} root={root} version={version} at="privacy/">
      <section className="py-12 md:py-20"><div className="wrap">
        <h1 className="headline">{w.privacy[lang]}</h1>
        <p className="mt-5 max-w-[60ch] text-lg text-quiet">{w.privacyLead[lang]}</p>
        {privacy.map(p => <div key={p.head.en} className="mt-10 max-w-[68ch]">
          <h2 className="display-font text-2xl">{p.head[lang]}</h2>
          <p className="mt-3">{p.text[lang]}</p>
          {p.more && <p className="mt-2"><a className="link" href={p.more.to}>{p.more.words[lang]}</a></p>}
        </div>)}
      </div></section>
    </Frame>
  )
}

export function Page({ lang, root, version, release, mac }: { lang: Lang; root: string; version: string; release: Release | null; mac: string }) {
  const L = (en: string, th: string) => (lang === 'th' ? th : en), say = (b: Both) => b[lang]
  const shot = (file: string, alt: string, more: Partial<ShotProps> = {}) => {
    const on = file.split('-')[0] as keyof typeof sizes, [width, height] = sizes[file as 'mac'] ?? sizes[on]
    return <Shot src={`${root}img/${file}.webp`} alt={alt} width={width} height={height} kind={on === 'ipad' ? 'tablet' : on === 'mac' || on === 'desk' || on === 'windows' || on === 'linux' ? 'desk' : 'phone'} {...more} />
  }
  const family: [string, string, string, string][] = [
    ['ipad-question', 'iPad', '1 / 9', L('List and chat side by side on an iPad', 'รายชื่อและแชตอยู่ข้างกันบน iPad')],
    ['iphone-question', 'iPhone', '10 / 15', L('A question to answer on an iPhone', 'คำถามที่รอคำตอบบน iPhone')],
    ['android-list', 'Android', '15 / 20', L('The list on Android', 'รายชื่อบน Android')],
    ['android-new', L('Android, a new session', 'Android เปิด session ใหม่'), '20 / 25', L('Opening a new session on Android', 'เปิด session ใหม่บน Android')],
  ]
  const desks: [string, string, string, string][] = [
    ['mac-details', 'Mac', '1 / 9', L('Chat and details on a Mac', 'แชตและรายละเอียดบน Mac')],
    ['windows-question', 'Windows', '9 / 17', L('A question on Windows, in light colours', 'คำถามบน Windows ในโหมดสว่าง')],
    ['linux-question', 'Linux', '17 / 25', L('A question on Linux, in light colours', 'คำถามบน Linux ในโหมดสว่าง')],
  ]
  const one = (file: string, alt: string) => <div className="flex justify-center">{shot(file, alt, { className: `lifted ${file.startsWith('iphone') || file.startsWith('android') ? 'w-64' : 'w-full max-w-xl'}` })}</div>
  const computer = (name: string, who: [string, 'works' | 'waits' | 'free'][]) => <div className="plate flex items-center gap-4"><b className="display-font mr-auto text-xl">{name}</b>{who.map(([n, s]) => <Face key={n} name={n} state={s} size={40} says={`${n}: ${s === 'works' ? L('works', 'กำลังทำงาน') : s === 'waits' ? L('waits for you', 'รอคุณ') : L('free', 'ว่าง')}`} />)}</div>
  return (
    <Frame lang={lang} root={root} version={version}>
      <section data-theme="one-light" className="leaf overflow-x-clip pt-10 pb-20 md:pt-16 md:pb-28">
        <div className="wrap">
          <div className="opening">
            <div className="opening-words">
              <h1 className="display">{say(w.h1).split('|').map(part => <span key={part}>{part} </span>)}</h1>
              <p className="mt-7 max-w-[46ch] text-lg md:text-xl">{say(w.lead)}</p>
              <p className="mt-8 flex flex-wrap gap-3">
                <a className="btn btn-primary btn-lg" href="#download">{say(w.start)}</a>
                <a className="btn btn-ghost btn-lg" href={repo}>{say(menu.source.words)}</a>
              </p>
              <p className="mt-5 max-w-[46ch]">{say(w.need)} <a className="link -my-2 inline-block py-2 whitespace-nowrap" href="#connect">{say(w.how)}</a></p>
              <p className="mt-1 max-w-[46ch]">{say(w.noPhone)}</p>
            </div>
            <div className="opening-friends">
              <div className="opening-phone">{shot('iphone-list', say(w.heroPhoneAlt), { eager: true, className: 'lifted' })}</div>
              <Friends src={`${root}img/cats.webp`} alt={L('A cat and a small robot cat talk with each other', 'แมวกับหุ่นยนต์แมวตัวเล็กกำลังคุยกัน')} width={967} height={668} />
            </div>
          </div>
          <div className="mt-14 md:mt-16">
            <Pointed ratio={1400 / 1383} picture={shot('mac-question', say(w.heroAlt), { eager: true, className: 'lifted' })} points={[
              { side: 'left', x: 2.2, y: 16.4, at: 7, title: L('All, or just one', 'เลือกดูทีละเครื่อง'), body: L('One tap for each of your computers.', 'แตะเลือกคอมที่อยากดูได้เลย') },
              { side: 'left', x: 1.2, y: 31, at: 29, isWaiting: true, title: L('It waits for you', 'ตัวนี้รอคุณ'), body: L('Orange, and always on top.', 'สีส้ม และอยู่บนสุดเสมอ') },
              { side: 'left', x: 2.1, y: 54.2, at: 53, title: L('It works right now', 'กำลังทำงาน'), body: L('The ring turns while it does.', 'วงแหวนหมุนตลอดที่มันทำงาน') },
              { side: 'right', x: 98.3, y: 32, at: 24, title: L('Just write', 'พิมพ์ไปได้เลย'), body: L('As you would to a friend.', 'เหมือนทักเพื่อน') },
              { side: 'right', x: 96.3, y: 62, at: 56, isWaiting: true, title: L('Answer with a tap', 'แตะตอบได้เลย'), body: L('It goes on at once, and you go back to your coffee.', 'มันทำต่อทันที คุณก็กลับไปกินกาแฟต่อ') },
            ]} />
          </div>
        </div>
      </section>

      <Section id="travel" title={say(w.travel)} lead={say(w.travelLead)}>
        <Travel
          first={L('your private line (Tailscale)', 'ทางส่วนตัวของคุณ (Tailscale)')} second="ssh"
          from={<div><p className="display-font text-2xl">{L('The device in your hand', 'เครื่องในมือคุณ')}</p><p className="said mt-4">{L('Push what is finished', 'push อันที่เสร็จแล้วได้เลย')}</p><p className="mt-4 max-w-[34ch] text-quiet">{L('No ssh key is on it. Lost the phone? Forget every device on the Mac.', 'ไม่มีกุญแจ ssh อยู่ในนี้ มือถือหายก็กดยกเลิกทุกเครื่องบน Mac')}</p></div>}
          via={<div className="plate"><img src={`${root}img/icon.webp`} width={56} height={56} alt="" /><p className="display-font mt-3 text-2xl">{L('Oracle One on your Mac', 'Oracle One บน Mac')}</p><p className="mt-2 text-quiet">{L('The original app. It knows all your computers, and opens a door for this one.', 'แอปตัวหลัก รู้จักคอมทุกเครื่องของคุณ และเปิดประตูให้แอปนี้')}</p></div>}
          to={[computer('studio', [['Petkeeper', 'works'], ['Solis', 'free']]), computer('attic', [['River', 'free'], ['Solis', 'works'], ['Pigment', 'free']]), computer('garden', [['Homekeeper', 'waits']])]}
        />
      </Section>

      <Section id="lost" title={say(w.lost)} lead={say(w.lostLead)} tone="raised">
        <div className="grid gap-6 lg:grid-cols-2">
          {[
            { isThere: false, title: L('It got lost on the way', 'หายระหว่างทาง'), then: L('Sent again: good, now it is there.', 'ส่งซ้ำ: ดี ถึงเสียที') },
            { isThere: true, title: L('It is there, and the answer got lost', 'ถึงแล้ว แต่คำตอบหาย'), then: L('Sent again: the same order, twice.', 'ส่งซ้ำ: ได้คำสั่งเดิมสองรอบ') },
          ].map(c => (
            <div key={c.title} className="min-w-0 rounded-box bg-base-100 p-6 md:p-9">
              <h3 className="text-2xl">{c.title}</h3>
              <div aria-hidden className="lost">
                <span className="said">push</span>
                <svg viewBox="0 0 300 80">{c.isThere ? <><path className="wire" d="M0 26H292" /><path className="wire" d="M282 18L292 26L282 34" /><path className="wire" d="M300 58H170" /><path className="wire is-cross" d="M143 48L163 68M163 48L143 68" /></> : <><path className="wire" d="M0 40H150" /><path className="wire is-cross" d="M160 30L180 50M180 30L160 50" /></>}</svg>
                <Face name="Homekeeper" state={c.isThere ? 'works' : 'free'} size={56} />
              </div>
              <p className={`text-lg font-semibold ${c.isThere ? 'text-waits' : 'text-info'}`}>{c.then}</p>
            </div>
          ))}
        </div>
        <p className="mt-10 max-w-[62ch] text-xl md:text-2xl">{L('So the app does not guess. It says the message may have arrived, looks into the chat as soon as the line is back, and only you send it again.', 'แอปเลยไม่เดา มันบอกตรง ๆ ว่าอาจถึงแล้ว พอเน็ตกลับมาก็เปิดแชตดูให้ก่อน ส่วนจะส่งอีกรอบไหม คุณเป็นคนกด')}</p>
      </Section>

      <Section id="inside" title={say(w.inside)} lead={say(w.insideLead)}>
        <div className="drops">
          <Drop x={92} y={48.3} title={L('Answer what it asks', 'ตอบสิ่งที่มันถาม')} shot={shot('ask', L('A card with three choices', 'การ์ดที่มีสามตัวเลือก'))}>{L('Read all of what it wants to do before you allow it.', 'อ่านได้ครบว่ามันจะทำอะไร ก่อนกดอนุญาต')}</Drop>
          <Drop x={88} y={47} title={L('See how far it is', 'ดูว่าไปถึงไหน')} shot={shot('mission', L('The mission of Solis with its milestones', 'ภารกิจของ Solis พร้อมแต่ละขั้น'))}>{L('Milestones, the step it is at, and what it needs from you.', 'ขั้นตอนใหญ่ งานที่กำลังทำ และเรื่องที่ต้องให้คุณช่วย')}</Drop>
          <Drop x={59.5} y={13} title={L('Find it by computer', 'หาตามเครื่อง')} shot={shot('tree', L('Each oracle with its computers as branches', 'oracle แต่ละตัวแตกกิ่งตามเครื่อง'))}>{L('One oracle, open in many places: the tree shows every one.', 'oracle ตัวเดียวเปิดอยู่หลายที่ แผนผังแสดงให้ครบ')}</Drop>
          <Drop x={45} y={25} title={L('Start one from the sofa', 'เปิดตัวใหม่จากโซฟา')} shot={shot('new', L('The form for a new session', 'ฟอร์มเปิด session ใหม่'))}>{L('Choose the computer, the folder and the first task. Files go along.', 'เลือกเครื่อง โฟลเดอร์ และงานแรก แนบไฟล์ไปด้วยได้')}</Drop>
        </div>
      </Section>

      <Section id="key" title={say(w.key)} lead={say(w.keyLead)} tone="ink">
        <Code file="lib/door/seal.dart" label={L('The code that makes the seals', 'โค้ดที่ทำตราประทับ')} show={L('Show the code', 'ดูโค้ด')} lines={sealLines} notes={[
          { from: 10, to: 10, title: L('The Mac proves itself first', 'Mac ต้องพิสูจน์ตัวก่อน'), body: L('The app makes up a number. Only who has the key can answer it rightly.', 'แอปสุ่มเลขขึ้นมา คนที่มีกุญแจเท่านั้นถึงจะตอบถูก') },
          { from: 13, to: 14, title: L('A seal for each request', 'หนึ่งคำขอ หนึ่งตรา'), body: L('It covers what is asked, where, and every letter of it. Changed on the way, it is refused.', 'ตราครอบทั้งคำสั่ง ที่อยู่ และเนื้อหาทุกตัวอักษร ถูกแก้กลางทางเมื่อไรก็ไม่ผ่าน') },
          { from: 21, to: 21, title: L('Nothing invented here', 'ไม่ได้คิดวิธีเอง'), body: L('HMAC with SHA-256, as everybody uses it. The key itself lies in the keychain or keystore of the device.', 'ใช้ HMAC กับ SHA-256 มาตรฐานทั่วไป ตัวกุญแจอยู่ใน keychain หรือ keystore ของเครื่อง') },
        ]} />
      </Section>

      <Section id="devices" title={say(w.devices)} lead={say(w.devicesLead)} tone="leaf">
        <div className="lg:hidden">
          <Pick name="device" label={L('Choose a device', 'เลือกเครื่อง')} items={[
            { words: 'iPhone', body: one('iphone-question', family[1]![3]) }, { words: 'iPad', body: one('ipad-question', family[0]![3]) }, { words: 'Android', body: one('android-list', family[2]![3]) },
            { words: 'Mac', body: one('mac-details', desks[0]![3]) }, { words: 'Windows', body: one('windows-question', desks[1]![3]) }, { words: 'Linux', body: one('linux-question', desks[2]![3]) },
          ]} />
        </div>
        <div className="family hidden lg:grid">
          {[...family.map(f => [...f, '1'] as const), ...desks.map(f => [...f, '2'] as const)].map(([file, name, col, alt, row]) => (
            <figure key={file} className={row === '2' ? 'is-wide' : ''} style={{ '--col': col, '--row': row } as React.CSSProperties}>{shot(file, alt, { className: 'lifted' })}<figcaption>{name}</figcaption></figure>
          ))}
        </div>
      </Section>

      <Section id="connect" title={say(w.connect)} lead={say(w.connectLead)}>
        <Steps items={[
          { title: L('Get the Mac ready', 'เตรียม Mac'), body: <><p>{L('No Claude Code yet? Run this first:', 'ยังไม่มี Claude Code ลงด้วยคำสั่งนี้ก่อน:')}</p><p className="my-2"><code className="command">curl -fsSL https://claude.ai/install.sh | bash</code></p><p>{L('Install ', 'ลง ')}<a className="link link-info" href="https://herdr.dev">herdr</a>{L(', the terminal your agents run in, and run this once:', ' ซึ่งเป็นเทอร์มินัลที่ agent อยู่ แล้วรันคำสั่งนี้หนึ่งครั้ง')}</p><p className="my-2"><code className="command">herdr integration install claude</code></p><p>{L('Then start a new Claude Code inside herdr and say hello to it. Put ', 'จากนั้นเปิด Claude Code ตัวใหม่ใน herdr แล้วทักมันหนึ่งคำ ลง ')}<a className="link link-info" href="https://tailscale.com/download">Tailscale</a>{L(' on every device you will use, with the same account.', ' ทุกเครื่องที่จะใช้ ด้วยบัญชีเดียวกัน')}</p></> },
          { title: L('Open the door on the Mac', 'เปิดประตูบน Mac'), body: <><p className="mb-3"><a className="btn btn-primary" href={mac}>{L('Oracle One for Mac', 'โหลด Oracle One สำหรับ Mac')} <span className="font-normal">.zip</span></a></p><p>{L('Unpack it and drag Oracle One into Applications. Apple has not checked it: open it once, then press Open Anyway under System Settings > Privacy & Security. Turn Tailscale on first. Then switch on Settings > iPad in Oracle One: a code and a link appear. They are for every device, not only an iPad.', 'แตก .zip แล้วลาก Oracle One ไปไว้ใน Applications แอปนี้ Apple ยังไม่ได้ตรวจ ให้เปิดหนึ่งครั้ง แล้วกด Open Anyway ที่ System Settings > Privacy & Security เปิด Tailscale ไว้ก่อน แล้วเปิดสวิตช์ที่ Settings > iPad ใน Oracle One จะมี QR กับลิงก์ขึ้นมา ใช้ได้กับทุกเครื่อง ไม่ใช่แค่ iPad')}</p></> },
          { title: L('Install this app', 'ลงแอปนี้'), body: <p><a className="link link-info" href="#download">{L('Choose the file for your device', 'เลือกไฟล์ของเครื่องที่จะใช้')}</a></p> },
          { title: L('Pair the two', 'จับคู่'), body: <p>{L('Press "Scan the code". On Windows and Linux, copy the link from Settings > iPad on the Mac and paste it. The link is a key: pass it on to nobody.', 'กด "สแกน QR จากคอม" ถ้าใช้ Windows หรือ Linux ให้คัดลอกลิงก์จาก Settings > iPad บน Mac มาวาง ลิงก์นี้คือกุญแจ อย่าส่งต่อให้ใคร')}</p> },
          { title: L('Write to somebody', 'ทักใครสักคน'), body: <p>{L('The Claude Code from step 1 is in the list already. Tap it and write.', 'Claude Code ที่เปิดไว้ในขั้นที่ 1 อยู่ในรายชื่อแล้ว แตะแล้วพิมพ์ได้เลย')}</p> },
        ]} />
      </Section>

      <Section id="download" title={say(w.download)} lead={say(w.downloadLead)} tone="raised">
        {fileOf(release, 'Desk', 'android.apk') && <p className="mb-8 max-w-[62ch] text-lg">{L('One Flutter has the chats. Desk Flutter shows everybody on one page: who works and who waits for you. Both can be on one device. Neither is the Oracle One that your Mac needs: ', 'One Flutter ไว้แชต ส่วน Desk Flutter เห็นทุกตัวในหน้าเดียวว่าใครทำอยู่ ใครรอคุณ ลงคู่กันในเครื่องเดียวได้ ทั้งสองไม่ใช่ Oracle One ตัวหลักบน Mac ')}<a className="link" href="#connect">{L('that one comes from step 2', 'ตัวนั้นโหลดจากขั้นที่ 2')}</a></p>}
        <dl className="divide-y divide-base-content/10 rounded-box border border-base-content/10 bg-base-100">
          {([
            ['Android', 'android.apk', L('Version 7 and later. From Google Play, or open the file on the phone and allow it to be installed. Stay with one of the two: to change, remove the app and connect again. The same file is for Android TV and Google TV, tried on an emulator so far.', 'Android 7 ขึ้นไป ลงจาก Google Play หรือเปิดไฟล์บนมือถือแล้วกดอนุญาตให้ติดตั้ง เลือกทางเดียว ถ้าจะเปลี่ยนต้องลบแอปแล้วต่อใหม่ ไฟล์เดียวกันใช้กับ Android TV และ Google TV ได้ ตอนนี้ลองแค่บน emulator')],
            ['Mac', 'macos-arm64.zip', L('Apple silicon, macOS 12 and later. Apple has not checked it: allow it under System Settings > Privacy & Security.', 'ชิป Apple, macOS 12 ขึ้นไป Apple ยังไม่ได้ตรวจ ต้องกดอนุญาตที่ System Settings > Privacy & Security')],
            ['Windows', 'windows-x64.zip', L('64 bit. Unpack the whole folder first. If SmartScreen asks: More info, then Run anyway.', '64 บิต แตกไฟล์ออกมาทั้งโฟลเดอร์ก่อน ถ้า SmartScreen เตือน กด More info แล้ว Run anyway')],
            ['Linux', 'linux-x64.tar.gz', L('64 bit, with GTK 3, libsecret and a keyring.', '64 บิต ต้องมี GTK 3, libsecret และโปรแกรมเก็บรหัส')],
            ['iPhone, iPad', '', L('Build it from the source for now.', 'ตอนนี้ต้อง build จากซอร์สโค้ดเอง')],
          ] as const).map(([name, end, about]) => (
            <div key={name} id={`get-${name.split(/[ ,]/)[0]!.toLowerCase()}`} className="grid scroll-mt-20 items-center gap-x-8 gap-y-3 px-6 py-5 md:grid-cols-[9rem_1fr_auto]">
              <dt className="display-font text-xl">{name}</dt>
              <dd className="max-w-[58ch] text-quiet">{about}</dd>
              <dd className="flex flex-wrap gap-2">{name === 'Android' && <a className="btn btn-primary" href={play} aria-label={L('Get Oracle One Flutter from Google Play', 'โหลด Oracle One Flutter จาก Google Play')}>Google Play</a>}{end === '' ? null : (['One', 'Desk'] as const).map(app => {
                const to = fileOf(release, app, end)
                // (no release at hand: the list of all files, and only once)
                return to ? <a key={app} className={`btn ${app === 'One' ? 'btn-primary' : 'btn-outline'}`} href={to} aria-label={L(`Get Oracle ${app} Flutter for ${name}`, `โหลด Oracle ${app} Flutter สำหรับ ${name}`)}>{app} Flutter <span className="font-normal">{end.slice(end.indexOf('.'))}</span></a> : app === 'One' ? <a key={app} className="btn btn-primary" href={releases}>One Flutter</a> : null
              })}{/* other processors, as soon as a release has them */}{(others[name] ?? []).flatMap(([kind, its]) => (['One', 'Desk'] as const).map(app => {
                const to = fileOf(release, app, its)
                return to && <a key={app + its} className="btn btn-ghost" href={to} aria-label={L(`Get Oracle ${app} Flutter for ${name}, ${kind}`, `โหลด Oracle ${app} Flutter สำหรับ ${name} ${kind}`)}>{app} Flutter <span className="font-normal">{kind}</span></a>
              }))}</dd>
            </div>
          ))}
        </dl>
        <p className="mt-5 max-w-[62ch] text-quiet">{L('In the making: ', 'กำลังทำ: ')}<a className="link" href={making.web}>{L('the browser', 'รุ่นเปิดในเบราว์เซอร์')}</a>{L(' and ', ' และ ')}<a className="link" href={making.tv}>{L('Fire TV', 'Fire TV')}</a></p>
        <p className="mt-8 flex flex-wrap gap-3">
          <a className="btn btn-primary btn-lg" href={releases}>{L('All files on GitHub', 'ไฟล์ทั้งหมดบน GitHub')}</a>
          <a className="btn btn-ghost btn-lg" href="./setup/">{say(w.setup)}</a>
          <a className="btn btn-ghost btn-lg" href={`${repo}#build`}>{say(w.build)}</a>
          <a className="btn btn-ghost btn-lg" href="./privacy/">{say(w.privacy)}</a>
        </p>
        {fileOf(release, 'Desk', 'android.apk') && <figure className="mt-14 max-w-3xl">{shot('desk-chat', L('Oracle Desk Flutter: who works and who waits, beside the chat with Homekeeper', 'Oracle Desk Flutter: ใครทำอยู่ ใครรอคุณ อยู่ข้างแชตกับ Homekeeper'), { className: 'lifted w-full' })}<figcaption className="mt-3 text-quiet">Desk Flutter</figcaption></figure>}
      </Section>
    </Frame>
  )
}
