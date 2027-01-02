import { expect, test } from 'bun:test'
import { existsSync } from 'node:fs'
import { join } from 'node:path'
import { renderToStaticMarkup } from 'react-dom/server'
import * as kit from '@oracle-one/kit'
import { html, privacyHtml, setupHtml } from '../build'
import { fileOf, macFile, macLink, play } from '../files'
import { macApp, menu, privacy, sealLines, words } from '../content'

const pages = { en: html('en'), th: html('th') }

test('the kit gives what a page needs', () => {
  expect(Object.keys(kit).sort()).toEqual(['Code', 'Drop', 'Face', 'Friends', 'Pick', 'Pointed', 'Section', 'ShareCard', 'Shot', 'SiteShell', 'Steps', 'Travel', 'both', 'colorOf'])
})

test('one small script of our own, and nothing that is fetched from elsewhere', () => {
  for (const p of [...Object.values(pages), setupHtml('en'), setupHtml('th'), privacyHtml('en'), privacyHtml('th')]) {
    expect(p.match(/<script/g)).toHaveLength(1)
    expect(/<script>([^<]*)<\/script>/.exec(p)![1]!.length).toBeLessThan(600)
    expect([...p.matchAll(/(?:src|href)="(\/[^"]*)"/g)].map(m => m[1])).toEqual([])
    expect([...p.matchAll(/(?:src|rel="stylesheet" href)="(https?:[^"]*)"/g)].map(m => m[1])).toEqual([])
  }
})

test('head, phone and foot show one menu, and each of its ways leads somewhere', () => {
  for (const p of Object.values(pages)) for (const m of menu.items) {
    expect(p.split(`href="${m.to}"`).length - 1).toBeGreaterThanOrEqual(3)
    expect(p).toContain(`id="${m.to.slice(1)}"`)
  }
})

test('every picture is there, with its size and words for who cannot see it', () => {
  for (const p of Object.values(pages)) for (const [tag] of p.matchAll(/<img[^>]*>/g)) {
    const src = /src="([^"]*)"/.exec(tag)![1]!
    expect(existsSync(join(import.meta.dir, '../public', src.replace(/^(\.\.?\/)+/, '')))).toBe(true)
    expect(tag).toMatch(/width="\d+"/)
    expect(tag).toMatch(src.includes('icon') ? /alt=""/ : /alt="[^"]{5,}"/)
  }
})

test('the Thai page is Thai: no sentence of the English one is left in it', () => {
  for (const [name, w] of Object.entries(words)) if (w.en !== w.th) expect({ name, isThere: pages.th.includes(w.en.split('|')[0]!) && name !== 'about' }).toEqual({ name, isThere: false })
  expect(pages.th).toContain('<html lang="th">')
})

test('the looks have a name of their own each time they change', () => {
  for (const l of ['en', 'th'] as const) expect(html(l, '', 'site.abc.css')).toContain(`href="${l === 'th' ? '../' : './'}site.abc.css"`)
})

test('one head on a page, and an oracle has the colour it has in the app', () => {
  for (const p of Object.values(pages)) expect(p.match(/<h1/g)).toHaveLength(1)
  // (from test/state/listing_test.dart and the pictures: Homekeeper is violet, Petkeeper teal)
  expect([kit.colorOf('Homekeeper'), kit.colorOf('Petkeeper')]).toEqual(['#8A4F9D', '#2F7F8E'])
})

test('a page cannot do without its frame: the kit draws the head', () => {
  expect(renderToStaticMarkup(<kit.Section id="a" title="A">b</kit.Section>)).not.toContain('<header')
})

test('each page has a card of its own for whoever shares it, in the size the sites want', async () => {
  for (const [lang, p] of Object.entries(pages)) {
    expect(p).toContain(`property="og:image" content="https://nat-build-with-oracle.github.io/oc-next-flutter/img/card-${lang}.jpg"`)
    const d = new DataView(await Bun.file(join(import.meta.dir, `../public/img/card-${lang}.jpg`)).arrayBuffer())
    // the size stands in the first SOF mark of a JPEG
    let i = 2
    while (d.getUint8(i + 1) < 0xc0 || d.getUint8(i + 1) > 0xc2) i += 2 + d.getUint16(i + 2)
    expect([d.getUint16(i + 7), d.getUint16(i + 5)]).toEqual([1200, 630])
    expect(d.byteLength).toBeLessThan(300_000)
  }
})

test('the code on the page is the code of the app, line by line', async () => {
  const real = (await Bun.file(join(import.meta.dir, '../../../lib/door/seal.dart')).text()).split('\n')
  for (const l of sealLines) expect(real[l.n - 1]!.trim()).toBe(l.text.trim())
})

test('each system has its own file, and nothing leads to one that is not there', () => {
  const tag = 'v1', all = ['android.apk', 'macos-arm64.zip', 'windows-x64.zip', 'linux-x64.tar.gz'], one = all.map(e => `OracleOneFlutter-${tag}-${e}`)
  for (const lang of ['en', 'th'] as const) {
    const p = html(lang, '', 'site.css', { tag, files: one })
    for (const f of one) expect(p).toContain(`/releases/download/${tag}/${f}"`)
    expect(p).not.toContain('OracleDeskFlutter')
    const both = html(lang, '', 'site.css', { tag, files: [...one, `OracleDeskFlutter-${tag}-windows-x64.zip`] })
    expect(both.match(/OracleDeskFlutter-/g)).toHaveLength(1)
    // without a release: the list, and no broken link
    expect(html(lang)).not.toContain('/releases/download/')
  }
  expect(fileOf({ tag, files: [] }, 'One', 'android.apk')).toBeNull()
})

test('a file for another processor is offered when a release has it, and not before', () => {
  const tag = 'v1', more = ['macos-intel.zip', 'linux-arm64.tar.gz'].map(e => `OracleOneFlutter-${tag}-${e}`)
  for (const lang of ['en', 'th'] as const) {
    for (const f of more) expect(html(lang, '', 'site.css', { tag, files: more })).toContain(`/releases/download/${tag}/${f}"`)
    expect(html(lang, '', 'site.css', { tag, files: [] })).not.toContain('Intel</span>')
  }
})

test('no button for a file bears the name of the other app, the one the Mac needs', () => {
  const tag = 'v1', p = html('en', '', 'site.css', { tag, files: [`OracleOneFlutter-${tag}-macos-arm64.zip`] })
  const button = /<a [^>]*releases\/download[^>]*>(.*?)<\/a>/.exec(p)!
  expect(button[1]!.replace(/<[^>]+>/g, '')).toBe('One Flutter .zip')
  expect(button[0]).toContain('Get Oracle One Flutter for Mac')
})

test('what one needs is said before the first download', () => {
  for (const p of Object.values(pages)) {
    const need = p.indexOf('macOS 26')
    expect(need).toBeGreaterThan(0)
    expect(need).toBeLessThan(p.indexOf('id="travel"'))
  }
})

test('the app for the Mac: straight to its file, or to the list when there is none', () => {
  expect(macLink({ tag: 'v2', files: [macFile] })).toBe(`${macApp}/download/v2/${macFile}`)
  expect([macLink(null), macLink({ tag: 'v2', files: ['Oracle-Desk-mac-arm64.zip'] })]).toEqual([macApp, macApp])
  for (const l of ['en', 'th'] as const) expect(html(l, '', 'site.css', null, macLink({ tag: 'v2', files: [macFile] }))).toContain(`href="${macApp}/download/v2/${macFile}"`)
})

test('the five steps name all that is needed, in the order in which it works', () => {
  for (const p of Object.values(pages)) {
    const steps = /<ol class="steps-line">([\s\S]*?)<\/ol>/.exec(p)![1]!, at = ['https://claude.ai/install.sh | bash', 'https://herdr.dev', 'herdr integration install claude', 'https://tailscale.com/download', macApp, 'Open Anyway', 'Settings &gt; iPad', 'href="#download"'].map(x => steps.indexOf(x))
    expect(at).not.toContain(-1)
    expect(at).toEqual([...at].sort((a, b) => a - b))
    expect(steps.match(/<li>/g)).toHaveLength(5)
  }
})

test('the page for an AI has the whole box of the guide, and its ways lead back', async () => {
  for (const [l, file] of [['en', 'setup.md'], ['th', 'setup.th.md']] as const) {
    const p = setupHtml(l), guide = await Bun.file(join(import.meta.dir, '../../../docs', file)).text()
    const box = /<pre[^>]*>([\s\S]*?)<\/pre>/.exec(p)![1]!.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&#x27;', "'").replaceAll('&amp;', '&')
    expect(guide).toContain('```text\n' + box + '\n```')
    for (const m of menu.items) expect(p).toContain(`href="../${m.to}"`)
    expect(pages[l]).toContain('href="./setup/"')
  }
})

test('whoever presses Download meets the files before the picture of Desk', () => {
  for (const l of ['en', 'th'] as const) {
    const p = html(l, '', 'site.css', { tag: 'v1', files: ['OracleOneFlutter-v1-android.apk', 'OracleDeskFlutter-v1-android.apk'] })
    expect(p.indexOf('desk-chat.webp')).toBeGreaterThan(p.indexOf('OracleOneFlutter-v1-android.apk'))
  }
})

test('Google Play stands once at Android, before the files, also when no release is at hand', () => {
  for (const l of ['en', 'th'] as const) for (const r of [null, { tag: 'v1', files: ['OracleOneFlutter-v1-android.apk'] }]) {
    const p = html(l, '', 'site.css', r), row = p.split('id="get-android"')[1]!.split('</div>')[0]!
    expect(p.split(`href="${play}"`)).toHaveLength(2)
    expect(row).toContain(`href="${play}"`)
    if (r) expect(row.indexOf(play)).toBeLessThan(row.indexOf('OracleOneFlutter-v1-android.apk'))
  }
})

test('the menu of systems promises nothing: what it shows as ready has a file, the rest says that it is being made', () => {
  const ends: Record<string, string> = { '#get-mac': 'macos-arm64.zip', '#get-windows': 'windows-x64.zip', '#get-linux': 'linux-x64.tar.gz', '#get-android': 'android.apk' }
  const items = menu.items.flatMap(m => m.panel ?? []).flatMap(g => g.items)
  expect([...new Set(items.filter(i => !i.soon).map(i => i.to))].sort()).toEqual(Object.keys(ends).sort())
  for (const l of ['en', 'th'] as const) {
    const p = html(l, '', 'site.css', { tag: 'v1', files: Object.values(ends).map(e => `OracleOneFlutter-v1-${e}`) })
    for (const i of items) if (i.to.startsWith('#')) {
      const row = p.split(`id="${i.to.slice(1)}"`)
      expect(row).toHaveLength(2)
      if (!i.soon) expect(row[1]!.split('</div>')[0]).toContain(ends[i.to]!)
    } else expect(i.to).toMatch(/^https:\/\/github\.com\/nat-build-with-oracle\/oc-next-flutter\/issues\/\d+$/)
    expect(p.split(`<small>${l === 'th' ? 'กำลังทำ' : 'in the making'}</small>`).length - 1).toBe(items.filter(i => i.soon).length)
    for (const i of items) expect(setupHtml(l)).toContain(`href="${i.to.startsWith('#') ? '../' : ''}${i.to}"`)
  }
})

test('the page on privacy says all of it in both languages, and every permission of the app stands there', async () => {
  for (const l of ['en', 'th'] as const) {
    const p = privacyHtml(l)
    expect(p.match(/<h2/g)!.length).toBeGreaterThanOrEqual(privacy.length)
    for (const x of privacy) expect(p).toContain(x.head[l])
    expect(p).toContain('https://developers.google.com/ml-kit/android-data-disclosure')
    expect(pages[l]).toContain('href="./privacy/"')
  }
  // a new permission needs words there first
  const manifest = await Bun.file(join(import.meta.dir, '../../../android/app/src/main/AndroidManifest.xml')).text()
  expect([...manifest.matchAll(/uses-permission android:name="android\.permission\.(\w+)"/g)].map(m => m[1])).toEqual(['INTERNET', 'CAMERA'])
})
