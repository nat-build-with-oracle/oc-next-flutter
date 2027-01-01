import type { ReactNode } from 'react'

export function Section({ id, title, lead, children, isRaised }: { id: string; title: string; lead?: string; children: ReactNode; isRaised?: boolean }) {
  return (
    <section id={id} aria-labelledby={`${id}-title`} className={`scroll-mt-16 py-20 md:py-28 ${isRaised ? 'bg-base-200' : ''}`}>
      <div className="wrap">
        <h2 id={`${id}-title`} className="max-w-[22ch] text-3xl font-semibold text-balance md:text-5xl">{title}</h2>
        {lead && <p className="mt-4 max-w-[58ch] text-lg text-quiet">{lead}</p>}
        <div className="mt-10 md:mt-14">{children}</div>
      </div>
    </section>
  )
}
