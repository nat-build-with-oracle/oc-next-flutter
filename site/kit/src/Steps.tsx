import type { ReactNode } from 'react'

/** Things that are done one after the other. */
export function Steps({ items }: { items: { title: string; body: ReactNode }[] }) {
  return (
    <ol className="divide-y divide-base-content/10 rounded-box border border-base-content/10 bg-base-100">
      {items.map((it, i) => (
        <li key={i} className="flex gap-5 p-6 md:gap-8 md:p-8">
          <span aria-hidden className="text-2xl font-semibold text-info tabular-nums">{i + 1}</span>
          <div><h3 className="text-xl font-semibold">{it.title}</h3><div className="mt-1 max-w-[60ch] text-quiet">{it.body}</div></div>
        </li>
      ))}
    </ol>
  )
}
