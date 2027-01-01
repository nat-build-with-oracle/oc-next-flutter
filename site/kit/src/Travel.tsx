import type { ReactNode } from 'react'

/** From one place through a second one to several: side by side, or one below the other on a phone. */
export function Travel({ from, via, to, first, second }: { from: ReactNode; via: ReactNode; to: ReactNode[]; first: string; second: string }) {
  const ends = to.map((_, i) => ((i + 0.5) * 300) / to.length)
  return (
    <div className="travel">
      <div className="travel-stop">{from}</div>
      <div className="travel-way"><span>{first}</span><svg viewBox="0 0 100 300" preserveAspectRatio="none" aria-hidden><path className="wire" d="M0 150H100" /><path className="wire-runs" pathLength={1} d="M0 150H100" /></svg></div>
      <div className="travel-stop">{via}</div>
      <div className="travel-way"><span>{second}</span><svg viewBox="0 0 100 300" preserveAspectRatio="none" aria-hidden>{ends.map(y => { const d = `M0 150C55 150 45 ${y} 100 ${y}`; return <g key={y}><path className="wire" d={d} /><path className="wire-runs is-later" pathLength={1} d={d} /></g> })}</svg></div>
      <ul className="travel-ends">{to.map((t, i) => <li key={i}>{t}</li>)}</ul>
    </div>
  )
}
