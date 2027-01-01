/** Real lines of a file. Those that matter are marked, and each mark leads to plain words beside it. */
export type CodeLine = { n: number; text: string }
export type CodeNote = { from: number; to: number; title: string; body: string }

export function Code({ file, lines, notes, label }: { file: string; lines: CodeLine[]; notes: CodeNote[]; label: string }) {
  return (
    <div className="code">
      <div className="code-file" role="region" aria-label={label} tabIndex={0}>
        <p className="code-name">{file}</p>
        <pre>{lines.map(l => {
          const k = notes.findIndex(m => l.n >= m.from && l.n <= m.to)
          return <code key={l.n} className={k < 0 ? '' : 'is-marked'}>{k >= 0 && notes[k]!.from === l.n ? <em aria-hidden>{k + 1}</em> : <b aria-hidden />}<i aria-hidden>{l.n}</i>{l.text || ' '}{'\n'}</code>
        })}</pre>
      </div>
      <ol className="code-notes">{notes.map((m, i) => <li key={m.from}><span aria-hidden>{i + 1}</span><div><b>{m.title}</b><p>{m.body}</p></div></li>)}</ol>
    </div>
  )
}
