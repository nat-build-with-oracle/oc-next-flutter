import { cpSync, mkdirSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import { renderToStaticMarkup } from 'react-dom/server'
import { ShareCard, Shot, type Lang } from '@oracle-one/kit'
import { words } from './content'
import { Page } from './page'

const site = join(import.meta.dir, '..'), out = join(site, 'dist')
/** Where it stands on the net: only for the cards that other sites show. Every link in the page itself is relative. */
const home = process.env.SITE_URL ?? 'https://nat-build-with-oracle.github.io/oc-next-flutter/'

const esc = (s: string) => s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!)

/** A whole page as HTML. No script is in it: React is at work here, and not at the reader's. */
export function html(lang: Lang, version = ''): string {
  const root = lang === 'th' ? '../' : './', own = lang === 'th' ? 'th/' : '', title = esc(words.title[lang]), about = esc(words.about[lang])
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<meta name="description" content="${about}">
<meta name="color-scheme" content="light dark">
<meta name="theme-color" content="#ffffff" media="(prefers-color-scheme: light)"><meta name="theme-color" content="#171717" media="(prefers-color-scheme: dark)">
<link rel="canonical" href="${home}${own}">
<link rel="alternate" hreflang="en" href="${home}"><link rel="alternate" hreflang="th" href="${home}th/">
<meta property="og:type" content="website"><meta property="og:title" content="${title}"><meta property="og:description" content="${about}"><meta property="og:url" content="${home}${own}"><meta property="og:site_name" content="Oracle One Flutter"><meta property="og:locale" content="${lang === 'th' ? 'th_TH' : 'en_US'}">
<meta property="og:image" content="${home}img/card-${lang}.jpg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta property="og:image:alt" content="${esc(words.cardAlt[lang])}">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:image" content="${home}img/card-${lang}.jpg">
<link rel="icon" href="${root}img/icon.webp">
<link rel="stylesheet" href="${root}site.css">
</head>
<body>${renderToStaticMarkup(<Page lang={lang} root={root} version={version} />)}</body>
</html>
`
}

/** The card of a page, to be photographed: `bun run build --cards` puts it beside the pages, and it is not deployed. */
const card = (lang: Lang) => `<!doctype html><html lang="${lang}" data-theme="one-dark"><meta charset="utf-8"><link rel="stylesheet" href="./site.css"><body>${renderToStaticMarkup(
  <ShareCard icon="./img/icon.webp" name="Oracle One Flutter" lines={words.h1[lang].split('|')} note={words.cardNote[lang]} picture={<Shot src="./img/iphone-list.webp" alt="" width={600} height={1304} kind="phone" eager />} />,
)}</body></html>`

if (import.meta.main) {
  rmSync(out, { recursive: true, force: true })
  mkdirSync(join(out, 'th'), { recursive: true })
  cpSync(join(import.meta.dir, 'public'), out, { recursive: true })
  mkdirSync(join(out, 'fonts'))
  for (const f of ['latin', 'thai']) cpSync(join(site, `node_modules/@fontsource-variable/anuphan/files/anuphan-${f}-wght-normal.woff2`), join(out, `fonts/anuphan-${f}.woff2`))
  const css = Bun.spawnSync(['bunx', '@tailwindcss/cli', '-i', join(import.meta.dir, 'site.css'), '-o', join(out, 'site.css'), '--minify'], { cwd: site, stderr: 'pipe' })
  if (css.exitCode !== 0) throw new Error(css.stderr.toString())
  const version = process.env.GITHUB_SHA?.slice(0, 7) ?? ''
  await Bun.write(join(out, 'index.html'), html('en', version))
  await Bun.write(join(out, 'th/index.html'), html('th', version))
  if (process.argv.includes('--cards')) for (const l of ['en', 'th'] as const) await Bun.write(join(out, `card-${l}.html`), card(l))
  await Bun.write(join(out, '.nojekyll'), '')
  console.log(`dist: ${(await Bun.file(join(out, 'site.css')).text()).length} letters of CSS, no script`)
}
