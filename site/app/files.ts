import { releases, repo } from './content'

/** The files of the newest release that is out. A tag alone is not enough: while its files are being made, every link to them leads nowhere. */
export type Release = { tag: string; files: string[] }

/** One file of an app for a system, or null when this release has none. */
export const fileOf = (r: Release | null, app: 'One' | 'Desk', end: string) => {
  const name = r && `Oracle${app}Flutter-${r.tag}-${end}`
  return name && r.files.includes(name) ? `${releases}/download/${r.tag}/${name}` : null
}

export async function newest(): Promise<Release | null> {
  const key = process.env.GITHUB_TOKEN
  const a = await fetch(`https://api.github.com/repos/${new URL(repo).pathname.slice(1)}/releases?per_page=5`, { headers: { accept: 'application/vnd.github+json', ...(key ? { authorization: `Bearer ${key}` } : {}) } })
  if (!a.ok) throw new Error(`releases: ${a.status}`)
  const all = (await a.json()) as { tag_name: string; draft: boolean; published_at: string; assets: { name: string; state: string }[] }[]
  const r = all.filter(r => !r.draft && r.assets.length > 0).sort((a, b) => b.published_at.localeCompare(a.published_at))[0]
  return r ? { tag: r.tag_name, files: r.assets.filter(f => f.state === 'uploaded').map(f => f.name) } : null
}
