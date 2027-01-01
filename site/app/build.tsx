import { cpSync, mkdirSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import { renderToStaticMarkup } from 'react-dom/server'
import { Friends, ShareCard, type Lang } from '@oracle-one/kit'
import { words } from './content'
import { newest, type Release } from './files'
import { Page } from './page'

const site = join(import.meta.dir, '..'), out = join(site, 'dist')
/** Where it stands on the net: only for the cards that other sites show. Every link in the page itself is relative. */
const home = process.env.SITE_URL ?? 'https://nat-build-with-oracle.github.io/oc-next-flutter/'

const esc = (s: string) => s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!)

/** A whole page as HTML. No script is in it: React is at work here, and not at the reader's.
 *  [css]: its name changes with what is in it. Else a browser that was here before puts the old looks on the new page. */
export function html(lang: Lang, version = '', css = 'site.css', release: Release | null = null): string {
  const root = lang === 'th' ? '../' : './', own = lang === 'th' ? 'th/' : '', title = esc(words.title[lang]), about = esc(words.about[lang])
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<meta name="description" content="${about}">
<meta name="color-scheme" content="light dark">
<meta name="theme-color" content="#6df45a">
<link rel="canonical" href="${home}${own}">
<link rel="alternate" hreflang="en" href="${home}"><link rel="alternate" hreflang="th" href="${home}th/">
<meta property="og:type" content="website"><meta property="og:title" content="${title}"><meta property="og:description" content="${about}"><meta property="og:url" content="${home}${own}"><meta property="og:site_name" content="Oracle One Flutter"><meta property="og:locale" content="${lang === 'th' ? 'th_TH' : 'en_US'}">
<meta property="og:image" content="${home}img/card-${lang}.jpg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta property="og:image:alt" content="${esc(words.cardAlt[lang])}">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:image" content="${home}img/card-${lang}.jpg">
<link rel="icon" href="${root}img/icon.webp">
<link rel="stylesheet" href="${root}${css}">
</head>
<body>${renderToStaticMarkup(<Page lang={lang} root={root} version={version} release={release} />)}</body>
</html>
`
}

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
  const release = await newest().catch(e => { if (process.env.CI) throw e; console.warn(String(e)); return null })
  if (!release && process.env.CI) throw new Error('no release with files')
  const version = process.env.GITHUB_SHA?.slice(0, 7) ?? ''
  const looks = await Bun.file(join(out, 'site.css')).text(), named = `site.${Bun.hash(looks).toString(36)}.css`
  await Bun.write(join(out, named), looks)
  await Bun.write(join(out, 'index.html'), html('en', version, named, release))
  await Bun.write(join(out, 'th/index.html'), html('th', version, named, release))
  if (process.argv.includes('--cards')) for (const l of ['en', 'th'] as const) await Bun.write(join(out, `card-${l}.html`), card(l))
  await Bun.write(join(out, '.nojekyll'), '')
  console.log(`dist: ${(await Bun.file(join(out, 'site.css')).text()).length} letters of CSS, no script, files of ${release?.tag ?? 'no release'}`)
}
