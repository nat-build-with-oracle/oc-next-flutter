import type { ReactNode } from 'react'

/** tone: leaf is the green of the icon, ink is dark whatever the reader's system says. */
export function Section({ id, title, lead, children, tone }: { id: string; title: string; lead?: string; children: ReactNode; tone?: 'leaf' | 'ink' | 'raised' }) {
  return (
    <section id={id} aria-labelledby={`${id}-title`} data-theme={tone === 'ink' ? 'one-dark' : tone === 'leaf' ? 'one-light' : undefined} className={`scroll-mt-16 overflow-x-clip py-20 text-base-content md:py-32 ${tone === 'leaf' ? 'leaf' : tone === 'ink' ? 'ink' : tone === 'raised' ? 'bg-base-200' : ''}`}>
      <div className="wrap">
        <h2 id={`${id}-title`} className="headline">{title}</h2>
        {lead && <p className={`mt-5 max-w-[56ch] text-lg md:text-xl ${tone === 'leaf' ? '' : 'text-quiet'}`}>{lead}</p>}
        <div className="mt-12 md:mt-16">{children}</div>
      </div>
    </section>
  )
}
