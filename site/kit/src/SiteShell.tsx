import type { ReactNode } from 'react'
import type { Menu } from './menu'
import { Panel } from './Panel'
import type { Lang } from './words'

export type ShellProps = { lang: Lang; menu: Menu; icon: string; other: { to: string; words: string }; labels: { menu: string; skip: string; dark: string; main: string; foot: string; all: string; soon: string }; foot: ReactNode; children: ReactNode }

/** The frame around every page. A page fills the middle and never draws a head or a menu of its own. */
export function SiteShell({ lang, menu, icon, other, labels, foot, children }: ShellProps) {
  const links = (className: string) => menu.items.map(m => <li key={m.to}><a className={className} href={m.to}>{m.words[lang]}</a></li>)
  return (
    <>
      <a href="#main" className="btn btn-primary fixed top-2 left-2 z-50 -translate-y-20 focus:translate-y-0">{labels.skip}</a>
      <header data-theme="one-light" className="bar sticky top-0 z-40 text-base-content">
        <div className="wrap flex h-16 items-center gap-2">
          <a href={menu.home.to} className="mr-auto flex display-font min-h-11 items-center gap-3 text-base whitespace-nowrap sm:text-lg"><img src={icon} width={32} height={32} alt="" />{menu.home.words[lang]}</a>
          <nav aria-label={labels.main} className="hidden min-[75rem]:block"><ul className="flex">{menu.items.map(m => <li key={m.to}>{m.panel ? <Panel item={m} lang={lang} all={labels.all} soon={labels.soon} /> : <a className="btn btn-ghost whitespace-nowrap" href={m.to}>{m.words[lang]}</a>}</li>)}</ul></nav>
          <a href={other.to} hrefLang={lang === 'en' ? 'th' : 'en'} className="btn btn-ghost px-2 sm:px-3">{other.words}</a>
          <a href={menu.source.to} className="btn btn-neutral hidden sm:inline-flex">{menu.source.words[lang]}</a>
          <details className="dropdown dropdown-end min-[75rem]:hidden">
            <summary className="btn btn-ghost btn-square" aria-label={labels.menu}><svg width="20" height="20" viewBox="0 0 20 20" aria-hidden><path d="M3 6h14M3 10h14M3 14h14" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" /></svg></summary>
            <ul className="menu dropdown-content z-10 mt-2 w-60 rounded-box border border-base-content/10 bg-base-200 p-2 text-base">{links('min-h-11 items-center')}<li><a className="min-h-11 items-center" href={menu.source.to}>{menu.source.words[lang]}</a></li></ul>
          </details>
        </div>
      </header>
      <main id="main">{children}</main>
      <footer data-theme="one-dark" className="ink py-14 text-base-content">
        <div className="wrap flex flex-wrap items-start gap-x-12 gap-y-6">
          <div className="max-w-[46ch] text-quiet">{foot}</div>
          <nav aria-label={labels.foot} className="md:ml-auto"><ul className="flex flex-wrap gap-x-6">{links('link link-hover inline-flex min-h-11 items-center')}<li><a className="link link-hover inline-flex min-h-11 items-center" href={menu.source.to}>{menu.source.words[lang]}</a></li></ul></nav>
        </div>
      </footer>
    </>
  )
}
