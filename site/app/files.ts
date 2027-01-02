import { macApp, releases, repo } from './content'

/** Oracle One Flutter in Google Play. Not offered in the EEA and the UK: see docs/store/countries.md. Desk is not there. */
export const play = 'https://play.google.com/store/apps/details?id=com.buildwithoracle.ocnext.flutter'

/** The files of the newest release that is out. A tag alone is not enough: while its files are being made, every link to them leads nowhere. */
export type Release = { tag: string; files: string[] }

/** One file of an app for a system, or null when this release has none. */
export const fileOf = (r: Release | null, app: 'One' | 'Desk', end: string) => {
  const name = r && `Oracle${app}Flutter-${r.tag}-${end}`
  return name && r.files.includes(name) ? `${releases}/download/${r.tag}/${name}` : null
}

/** The app for the Mac itself, from its own repository: straight to the file, for in the list of releases it lies far down and folded away. */
export const macFile = 'Oracle-One-mac-arm64.zip'
export const macLink = (r: Release | null) => (r?.files.includes(macFile) ? `${macApp}/download/${r.tag}/${macFile}` : macApp)

/** [has]: only a release that has this file counts. All are pre-releases, so GitHub's own "latest" finds none. */
export async function newest(of = repo, has = ''): Promise<Release | null> {
  const key = process.env.GITHUB_TOKEN
  const a = await fetch(`https://api.github.com/repos/${new URL(of).pathname.slice(1)}/releases?per_page=5`, { headers: { accept: 'application/vnd.github+json', ...(key ? { authorization: `Bearer ${key}` } : {}) } })
  if (!a.ok) throw new Error(`releases: ${a.status}`)
  const all = (await a.json()) as { tag_name: string; draft: boolean; published_at: string; assets: { name: string; state: string }[] }[]
  const r = all.filter(r => !r.draft && (has ? r.assets.some(f => f.name === has && f.state === 'uploaded') : r.assets.length > 0)).sort((a, b) => b.published_at.localeCompare(a.published_at))[0]
  return r ? { tag: r.tag_name, files: r.assets.filter(f => f.state === 'uploaded').map(f => f.name) } : null
}
