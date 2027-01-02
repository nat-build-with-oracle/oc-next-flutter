import { cpSync, mkdirSync, readFileSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import type { ReactElement } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { Friends, ShareCard, type Lang } from '@oracle-one/kit'
import { macApp, words } from './content'
import { macFile, macLink, newest, type Release } from './files'
import { Page, PrivacyPage, SetupPage } from './page'

const site = join(import.meta.dir, '..'), out = join(site, 'dist')
/** Where it stands on the net: only for the cards that other sites show. Every link in the page itself is relative. */
const home = process.env.SITE_URL ?? 'https://nat-build-with-oracle.github.io/oc-next-flutter/'

const esc = (s: string) => s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!)

/** The only script: a menu closes when something in it was chosen (or beside it), and a button copies. Without it everything can still be read. */
const script = `document.addEventListener('click',e=>{const t=e.target;document.querySelectorAll('details.dropdown[open]').forEach(d=>{if(!d.contains(t)||t.closest('a'))d.open=false});const b=t.closest('[data-copy]');if(!b)return;const p=document.querySelector(b.dataset.copy);navigator.clipboard.writeText(p.textContent).then(()=>{b.textContent=b.dataset.done},()=>getSelection().selectAllChildren(p))})`

/** A whole page as HTML. React is at work here, and not at the reader's.
 *  [css]: its name changes with what is in it. Else a browser that was here before puts the old looks on the new page. */
function whole(lang: Lang, at: '' | 'setup/' | 'privacy/', title: string, about: string, css: string, body: (root: string) => ReactElement) {
  const root = (lang === 'th' ? '../' : './') + (at && '../'), own = (lang === 'th' ? 'th/' : '') + at
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<meta name="description" content="${esc(about)}">
<meta name="color-scheme" content="light dark">
<meta name="theme-color" content="#6df45a">
<link rel="canonical" href="${home}${own}">
<link rel="alternate" hreflang="en" href="${home}${at}"><link rel="alternate" hreflang="th" href="${home}th/${at}">
<meta property="og:type" content="website"><meta property="og:title" content="${esc(title)}"><meta property="og:description" content="${esc(about)}"><meta property="og:url" content="${home}${own}"><meta property="og:site_name" content="Oracle One Flutter"><meta property="og:locale" content="${lang === 'th' ? 'th_TH' : 'en_US'}">
<meta property="og:image" content="${home}img/card-${lang}.jpg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta property="og:image:alt" content="${esc(words.cardAlt[lang])}">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:image" content="${home}img/card-${lang}.jpg">
<link rel="icon" href="${root}img/icon.webp">
<link rel="stylesheet" href="${root}${css}">
</head>
<body>${renderToStaticMarkup(body(root))}<script>${script}</script></body>
</html>
`
}

export const html = (lang: Lang, version = '', css = 'site.css', release: Release | null = null, mac = macApp) =>
  whole(lang, '', words.title[lang], words.about[lang], css, root => <Page lang={lang} root={root} version={version} release={release} mac={mac} />)

/** The box for an AI stands in docs/setup*.md, and only there. */
export function setupHtml(lang: Lang, version = '', css = 'site.css') {
  const file = lang === 'th' ? 'setup.th.md' : 'setup.md', box = /```text\n([\s\S]*?)\n```/.exec(readFileSync(join(site, '../docs', file), 'utf8'))?.[1]
  if (!box) throw new Error(`no box in docs/${file}`)
  return whole(lang, 'setup/', `${words.setup[lang]}: Oracle One Flutter`, words.setupLead[lang], css, root => <SetupPage lang={lang} root={root} version={version} box={box} />)
}

/** What the app does with what it is told. The stores ask for it, and lead to it. */
export const privacyHtml = (lang: Lang, version = '', css = 'site.css') =>
  whole(lang, 'privacy/', `${words.privacy[lang]}: Oracle One Flutter`, words.privacyLead[lang], css, root => <PrivacyPage lang={lang} root={root} version={version} />)

/** The card of a page, to be photographed: `bun run build --cards` puts it beside the pages, and it is not deployed. */
const card = (lang: Lang) => `<!doctype html><html lang="${lang}" data-theme="one-light"><meta charset="utf-8"><link rel="stylesheet" href="./site.css"><body>${renderToStaticMarkup(
  <ShareCard icon="./img/icon.webp" name="Oracle One Flutter" lines={words.h1[lang].split('|')} note={words.cardNote[lang]} picture={<Friends src="./img/cats.webp" alt="" width={967} height={668} />} />,
)}</body></html>`

if (import.meta.main) {
  rmSync(out, { recursive: true, force: true })
  mkdirSync(join(out, 'th'), { recursive: true })
  cpSync(join(import.meta.dir, 'public'), out, { recursive: true })
  mkdirSync(join(out, 'fonts'))
  for (const f of ['latin', 'thai']) cpSync(join(site, `node_modules/@fontsource-variable/anuphan/files/anuphan-${f}-wght-normal.woff2`), join(out, `fonts/anuphan-${f}.woff2`))
  for (const s of ['latin', 'thai']) for (const w of [500, 600]) cpSync(join(site, `node_modules/@fontsource/mitr/files/mitr-${s}-${w}-normal.woff2`), join(out, `fonts/mitr-${s}-${w}.woff2`))
  cpSync(join(site, 'node_modules/@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-400-normal.woff2'), join(out, 'fonts/plex-mono.woff2'))
  const css = Bun.spawnSync(['bunx', '@tailwindcss/cli', '-i', join(import.meta.dir, 'site.css'), '-o', join(out, 'site.css'), '--minify'], { cwd: site, stderr: 'pipe' })
  if (css.exitCode !== 0) throw new Error(css.stderr.toString())
  // (at home without the net the buttons lead to the list of all files; the page that is published does not go out like that)
  const none = (e: unknown) => { if (process.env.CI) throw e; console.warn(String(e)); return null }
  const [release, forMac] = await Promise.all([newest().catch(none), newest(macApp.replace(/\/releases$/, ''), macFile).catch(none)])
  if (!(release && forMac) && process.env.CI) throw new Error('no release with files')
  const version = process.env.GITHUB_SHA?.slice(0, 7) ?? ''
  const looks = await Bun.file(join(out, 'site.css')).text(), named = `site.${Bun.hash(looks).toString(36)}.css`
  await Bun.write(join(out, named), looks)
  await Bun.write(join(out, 'index.html'), html('en', version, named, release, macLink(forMac)))
  await Bun.write(join(out, 'th/index.html'), html('th', version, named, release, macLink(forMac)))
  await Bun.write(join(out, 'setup/index.html'), setupHtml('en', version, named))
  await Bun.write(join(out, 'th/setup/index.html'), setupHtml('th', version, named))
  await Bun.write(join(out, 'privacy/index.html'), privacyHtml('en', version, named))
  await Bun.write(join(out, 'th/privacy/index.html'), privacyHtml('th', version, named))
  if (process.argv.includes('--cards')) for (const l of ['en', 'th'] as const) await Bun.write(join(out, `card-${l}.html`), card(l))
  await Bun.write(join(out, '.nojekyll'), '')
  console.log(`dist: ${(await Bun.file(join(out, 'site.css')).text()).length} letters of CSS, files of ${release?.tag ?? 'no release'}, for the Mac ${forMac?.tag ?? 'no release'}`)
}
