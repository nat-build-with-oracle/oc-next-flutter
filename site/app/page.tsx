import { ChatRow, Feature, Pick, Section, Shot, SiteShell, Steps, type Both, type Lang, type ShotProps } from '@oracle-one/kit'
import { macApp, menu, releases, repo, words as w } from './content'

const sizes = { mac: [1600, 1105], iphone: [600, 1304], ipad: [1100, 1595], android: [600, 1333], windows: [1028, 721], linux: [1100, 760], ask: [600, 790], tree: [600, 1000], mission: [600, 1000], new: [600, 1000] } as const

export function Page({ lang, root, version }: { lang: Lang; root: string; version: string }) {
  const L = (en: string, th: string) => (lang === 'th' ? th : en), say = (b: Both) => b[lang]
  const shot = (file: string, alt: string, more: Partial<ShotProps> = {}) => {
    const on = file.split('-')[0] as keyof typeof sizes, [width, height] = sizes[on]
    return <Shot src={`${root}img/${file}.webp`} alt={alt} width={width} height={height} kind={on === 'ipad' ? 'tablet' : on === 'mac' || on === 'windows' || on === 'linux' ? 'desk' : 'phone'} {...more} />
  }
  const phone = 'w-64 md:w-72'
  return (
    <SiteShell
      lang={lang} menu={menu} icon={`${root}img/icon.webp`}
      other={lang === 'en' ? { to: 'th/', words: 'ไทย' } : { to: '../', words: 'English' }}
      labels={{ menu: L('Menu', 'เมนู'), skip: L('Skip to content', 'ข้ามไปเนื้อหา'), dark: '', main: L('Main', 'เมนูหลัก'), foot: L('Foot of the page', 'ท้ายหน้า') }}
      foot={<><p>{say(w.foot)}</p><p className="mt-2 text-sm">{version}</p></>}
    >
      <section className="overflow-hidden pt-14 md:pt-24">
        <div className="wrap">
          <h1 className="display">{say(w.h1).split('|').map(part => <span key={part}>{part} </span>)}</h1>
          <p className="mt-6 max-w-[52ch] text-lg text-quiet md:text-xl">{say(w.lead)}</p>
          <p className="mt-8 flex flex-wrap gap-3">
            <a className="btn btn-primary btn-lg" href="#download">{say(w.start)}</a>
            <a className="btn btn-ghost btn-lg" href={repo}>{say(menu.source.words)}</a>
          </p>
          <div className="relative mt-14 flex justify-center pb-10 md:mt-20 md:block md:pr-28">
            {shot('mac-chat', say(w.heroAlt), { eager: true, className: 'hidden w-full md:block' })}
            {shot('iphone-list', say(w.heroPhoneAlt), { eager: true, className: 'w-64 md:absolute md:right-0 md:bottom-0 md:w-60' })}
          </div>
        </div>
      </section>

      <Section id="glance" title={say(w.glance)} lead={say(w.glanceLead)}>
        <ul className="max-w-2xl divide-y divide-base-content/10 rounded-box border border-base-content/10">
          <ChatRow name="Homekeeper" place="garden" state="waits" time="14:04" line={L('Pick one: What goes up first?', 'ให้คุณเลือก: ส่งอะไรขึ้นก่อนดี')} isNew />
          <ChatRow name="Petkeeper" place="studio" state="works" time="14:05" line={L('Reads collar.log', 'กำลังอ่าน collar.log')} />
          <ChatRow name="River" place="attic" state="free" time="13:54" line={L('Up 4 cm in one hour. Still 60 cm below the warning line.', 'ขึ้น 4 ซม. ในหนึ่งชั่วโมง ยังต่ำกว่าเส้นเตือน 60 ซม.')} isNew />
          <ChatRow name="Night Watch" place="attic" state="sleeps" time="08:00" line={L('Asleep. A message wakes it.', 'หลับอยู่ ส่งข้อความแล้วจะตื่น')} />
        </ul>
      </Section>

      <Section id="devices" title={say(w.devices)} lead={say(w.devicesLead)} isRaised>
        <Pick name="device" label={L('Choose a device', 'เลือกเครื่อง')} items={[
          { words: 'iPhone', body: <div className="flex flex-wrap justify-center gap-6">{shot('iphone-list', L('The list on an iPhone', 'รายชื่อบน iPhone'), { className: phone })}{shot('iphone-question', L('A question to answer on an iPhone', 'คำถามที่รอคำตอบบน iPhone'), { className: `${phone} hidden sm:block` })}</div> },
          { words: 'iPad', body: <div className="flex justify-center">{shot('ipad-question', L('List and chat side by side on an iPad', 'รายชื่อและแชตอยู่ข้างกันบน iPad'), { className: 'w-full max-w-xl' })}</div> },
          { words: 'Android', body: <div className="flex flex-wrap justify-center gap-6">{shot('android-list', L('The list on Android', 'รายชื่อบน Android'), { className: phone })}{shot('android-new', L('Opening a new session on Android', 'เปิด session ใหม่บน Android'), { className: `${phone} hidden sm:block` })}</div> },
          { words: 'Mac', body: shot('mac-details', L('Chat and details on a Mac', 'แชตและรายละเอียดบน Mac'), { className: 'mx-auto w-full max-w-4xl' }) },
          { words: 'Windows', body: shot('windows-question', L('A question on Windows, in light colours', 'คำถามบน Windows ในโหมดสว่าง'), { className: 'mx-auto w-full max-w-4xl' }) },
          { words: 'Linux', body: shot('linux-question', L('A question on Linux, in light colours', 'คำถามบน Linux ในโหมดสว่าง'), { className: 'mx-auto w-full max-w-4xl' }) },
        ]} />
      </Section>

      <Section id="inside" title={say(w.inside)}>
        <div className="space-y-20 md:space-y-28">
          <Feature title={L('Answer what it asks', 'ตอบสิ่งที่มันถาม')} shot={shot('ask', L('A card with three choices', 'การ์ดที่มีสามตัวเลือก'), { className: phone })}>
            <p>{L('When an oracle needs a yes, a no or a choice, the question stands in its chat. You can read all of what it wants to do before you allow it.', 'เวลา oracle ต้องการคำอนุญาตหรือให้เลือก คำถามจะขึ้นในแชต คุณอ่านได้ครบว่ามันจะทำอะไรก่อนกดอนุญาต')}</p>
          </Feature>
          <Feature isTurned title={L('See how far each one is', 'ดูว่าแต่ละตัวไปถึงไหน')} shot={shot('mission', L('The mission of Solis with its milestones', 'ภารกิจของ Solis พร้อมแต่ละขั้น'), { className: phone })}>
            <p>{L('An oracle can write down its mission: the milestones, the step it is at, and what it needs from you.', 'oracle เขียนภารกิจของตัวเองได้ ทั้งขั้นตอนใหญ่ งานที่กำลังทำ และเรื่องที่ต้องให้คุณช่วย')}</p>
          </Feature>
          <Feature title={L('Find it by computer', 'หาได้ตามเครื่อง')} shot={shot('tree', L('Each oracle with its computers as branches', 'oracle แต่ละตัวแตกกิ่งตามเครื่อง'), { className: phone })}>
            <p>{L('The same oracle may be open on several computers. The tree shows each one once, with every place it is at.', 'oracle ตัวเดียวอาจเปิดอยู่หลายเครื่อง แบบต้นไม้จะแสดงชื่อครั้งเดียว แล้วแยกให้เห็นทุกที่ที่มันอยู่')}</p>
          </Feature>
          <Feature isTurned title={L('Open a new session from the sofa', 'เปิด session ใหม่ได้จากโซฟา')} shot={shot('new', L('The form for a new session', 'ฟอร์มเปิด session ใหม่'), { className: phone })}>
            <p>{L('Choose the computer, the folder and the first task. Send photos and files of any kind along.', 'เลือกเครื่อง โฟลเดอร์ และงานแรก แนบรูปหรือไฟล์ชนิดใดก็ได้ไปด้วย')}</p>
          </Feature>
        </div>
      </Section>

      <Section id="key" title={say(w.key)} lead={say(w.keyLead)} isRaised>
        <dl className="grid gap-x-16 gap-y-10 md:grid-cols-3">
          {[
            [L('The Mac proves itself first', 'Mac ต้องพิสูจน์ตัวก่อน'), L('Before the app asks for anything, the Mac has to show that it knows the same key.', 'ก่อนแอปจะถามอะไร Mac ต้องแสดงให้เห็นก่อนว่ารู้กุญแจดอกเดียวกัน')],
            [L('Every request is sealed', 'ทุกคำขอมีตราประทับ'), L('A seal made with the key fits one request only. Changed on the way, it is refused.', 'ตราที่ทำจากกุญแจใช้ได้กับคำขอเดียว ถ้าถูกแก้ระหว่างทางจะถูกปฏิเสธ')],
            [L('It stays in the keychain', 'เก็บไว้ในที่เก็บรหัสของเครื่อง'), L('The key lies in the keychain or keystore of your device, and you can forget every device on the Mac at once.', 'กุญแจอยู่ใน keychain หรือ keystore ของเครื่องคุณ และสั่งเลิกใช้ทุกเครื่องพร้อมกันได้จาก Mac')],
          ].map(([t, d]) => <div key={t}><dt className="text-xl font-semibold">{t}</dt><dd className="mt-2 text-quiet">{d}</dd></div>)}
        </dl>
      </Section>

      <Section id="connect" title={say(w.connect)} lead={say(w.connectLead)}>
        <Steps items={[
          { title: L('Open the door on your Mac', 'เปิดประตูบน Mac'), body: <p>{L('In ', 'ใน ')}<a className="link link-info" href={macApp}>{L('Oracle One for Mac', 'Oracle One สำหรับ Mac')}</a>{L(', open Settings > iPad. It shows a code.', ' เข้า Settings > iPad จะมี QR ขึ้นมา')}</p> },
          { title: L('Scan it here', 'สแกนด้วยเครื่องนี้'), body: <p>{L('Press "Scan the code". On Windows and Linux, paste the link instead.', 'กด "สแกน QR จากคอม" ถ้าใช้ Windows หรือ Linux ให้วางลิงก์แทน')}</p> },
          { title: L('Write to somebody', 'ทักใครสักคน'), body: <p>{L('Everybody is in the list already. Tap one and write.', 'ทุกตัวอยู่ในรายชื่อแล้ว แตะสักตัวแล้วพิมพ์ได้เลย')}</p> },
        ]} />
      </Section>

      <Section id="download" title={say(w.download)} lead={say(w.downloadLead)} isRaised>
        <dl className="divide-y divide-base-content/10 rounded-box border border-base-content/10 bg-base-100">
          {[
            ['Android', L('Version 7 and later. Open the file on the phone and allow it to be installed.', 'Android 7 ขึ้นไป เปิดไฟล์บนมือถือแล้วกดอนุญาตให้ติดตั้ง')],
            ['Mac', L('Apple silicon, macOS 12 and later. Apple has not checked it: allow it under System Settings > Privacy & Security.', 'ชิป Apple, macOS 12 ขึ้นไป Apple ยังไม่ได้ตรวจ ต้องกดอนุญาตที่ System Settings > Privacy & Security')],
            ['Windows', L('64 bit. Unpack the whole folder first. If SmartScreen asks: More info, then Run anyway.', '64 บิต แตกไฟล์ออกมาทั้งโฟลเดอร์ก่อน ถ้า SmartScreen เตือน กด More info แล้ว Run anyway')],
            ['Linux', L('64 bit, with GTK 3, libsecret and a keyring.', '64 บิต ต้องมี GTK 3, libsecret และโปรแกรมเก็บรหัส')],
            ['iPhone, iPad', L('Build it from the source for now.', 'ตอนนี้ต้อง build จากซอร์สโค้ดเอง')],
          ].map(([t, d]) => <div key={t} className="grid gap-x-8 gap-y-1 px-6 py-5 sm:grid-cols-[9rem_1fr]"><dt className="text-lg font-semibold">{t}</dt><dd className="max-w-[64ch] text-quiet">{d}</dd></div>)}
        </dl>
        <p className="mt-8 flex flex-wrap gap-3">
          <a className="btn btn-primary btn-lg" href={releases}>{L('All files on GitHub', 'ไฟล์ทั้งหมดบน GitHub')}</a>
          <a className="btn btn-ghost btn-lg" href={`${repo}#build`}>{say(w.build)}</a>
        </p>
      </Section>
    </SiteShell>
  )
}
