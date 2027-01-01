import type { ReactNode } from 'react'

/** A spot on a picture, in hundredths of its width and height, and what it means. */
export type Point = { x: number; y: number; side: 'left' | 'right'; /** where the words stand, in hundredths of the height */ at: number; title: string; body: string; isWaiting?: boolean }

/** A real picture, and a line from each spot to its words. Narrow: numbers on the picture, and the words below. */
export function Pointed({ picture, points, ratio }: { picture: ReactNode; points: Point[]; /** width by height of the picture */ ratio: number }) {
  // the whole figure is 1000 wide, the picture in its middle 560
  const left = 220, wide = 560, high = wide / ratio
  return (
    <figure className="pointed">
      <div className="pointed-picture">
        {picture}
        {points.map((p, i) => <span key={i} aria-hidden className={`pointed-number ${p.isWaiting ? 'is-waiting' : ''}`} style={{ left: `${p.x}%`, top: `${p.y}%` }}>{i + 1}</span>)}
      </div>
      <svg className="pointed-lines" viewBox={`0 0 1000 ${high}`} aria-hidden>
        {points.map((p, i) => {
          const x = left + (wide * p.x) / 100, y = (high * p.y) / 100, to = p.side === 'left' ? 196 : 804, h = (high * p.at) / 100 + 13, turn = p.side === 'left' ? 208 : 792, r = Math.min(8, Math.abs(h - y) / 2), down = h > y ? 1 : -1, out = p.side === 'left' ? -1 : 1
          const d = Math.abs(h - y) < 2 ? `M${x} ${y}H${to}` : `M${x} ${y}H${turn - out * r}Q${turn} ${y} ${turn} ${y + down * r}V${h - down * Math.min(r, 6)}Q${turn} ${h} ${turn + out * 6} ${h}H${to}`
          return <g key={i} className={p.isWaiting ? 'is-waiting' : ''}><path className="wire-under" d={d} /><path className="wire" pathLength={1} style={{ animationDelay: `${0.35 + i * 0.16}s` }} d={d} /><circle className="wire-end" cx={x} cy={y} r="4.5" /></g>
        })}
      </svg>
      <ol className="pointed-words">
        {points.map((p, i) => (
          <li key={i} className={`on-${p.side}`} style={{ '--at': `${p.at}%` } as React.CSSProperties}>
            <span aria-hidden className={`pointed-key ${p.isWaiting ? 'is-waiting' : ''}`}>{i + 1}</span>
            <div><b>{p.title}</b><p>{p.body}</p></div>
          </li>
        ))}
      </ol>
    </figure>
  )
}
