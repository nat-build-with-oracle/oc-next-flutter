import type { MenuItem, PanelGroup } from './menu'
import type { Lang } from './words'

const signs: Record<PanelGroup['sign'], string> = {
  computer: 'M4 5h16v11H4zM2 19h20',
  phone: 'M7 2.5h10v19H7zM11 18.5h2',
  browser: 'M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18M3 12h18M12 3c5 5 5 13 0 18M12 3c-5 5-5 13 0 18',
  tv: 'M3 7h18v12H3zM8 3l4 4l4-4',
}

/** A menu item that opens a panel of groups. Without a script: a details element, as the menu of the phone. */
export function Panel({ item, lang, all, soon }: { item: MenuItem; lang: Lang; all: string; soon: string }) {
  return (
    <details className="dropdown dropdown-end panel">
      <summary className="btn btn-ghost whitespace-nowrap">{item.words[lang]}<svg className="panel-arrow" width="12" height="12" viewBox="0 0 12 12" aria-hidden><path d="M2 4l4 4l4-4" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" /></svg></summary>
      <div className="dropdown-content panel-sheet">
        <div className="panel-groups">
          {item.panel!.map(g => (
            <div key={g.words.en}>
              <p className="panel-head">{g.words[lang]}</p>
              <ul>{g.items.map(i => (
                <li key={i.name.en}><a href={i.to}>
                  <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden><path d={signs[g.sign]} fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" /></svg>
                  <span><b>{i.name[lang]}</b>{i.soon && <small>{soon}</small>}</span>
                </a></li>
              ))}</ul>
            </div>
          ))}
        </div>
        <a className="panel-all" href={item.to}>{all} <span aria-hidden>→</span></a>
      </div>
    </details>
  )
}
