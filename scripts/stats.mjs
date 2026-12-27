// Generate a GitHub-only download breakdown. Never contact installed clients.
import { execFileSync } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import { join } from 'node:path'

const repo = process.env.GITHUB_REPOSITORY || 'srayuth089/rugenesis'
const [owner, name] = repo.split('/')
const out = process.argv[2] || 'dist'
const api = (...args) => JSON.parse(execFileSync('gh', ['api', ...args], { maxBuffer: 32 << 20 }))
const pages = api('--paginate', '--slurp', `repos/${repo}/releases?per_page=100`)
const assets = pages.flat().filter(r => !r.draft).flatMap(r => r.assets)
function downloads(file) {
  return assets.filter(a => a.name === file).reduce((n, a) => n + a.download_count, 0)
}
const info = api('graphql', '-f', 'owner=' + owner, '-f', 'name=' + name, '-f', `query=
  query($owner: String!, $name: String!) {
    repository(owner: $owner, name: $name) {
      stargazerCount forkCount
      issues(states: OPEN) { totalCount }
      pullRequests { totalCount }
    }
  }`).data.repository
const counts = [
  downloads('rugenesis-linux-amd64.run'),
  downloads('rugenesis-linux-arm64.run'),
  downloads('rugenesis.deb')
]
const total = counts.reduce((a,b) => a+b, 0)
const community = [info.stargazerCount, info.forkCount, info.pullRequests.totalCount, info.issues.totalCount]
if (![total, ...counts, ...community].every(n => Number.isSafeInteger(n) && n >= 0)) throw Error('Unexpected GitHub data')
const [amd64, arm64, deb] = counts
const [stars, forks, pullRequests, openIssues] = community
const data = { downloads: {total, amd64, arm64, deb}, stars, forks, pullRequests, openIssues }
writeFileSync(join(out, 'stats.json'), JSON.stringify(data, null, 2) + '\n')

const number = n => n.toLocaleString('en-US', n >= 100000 ? { notation: 'compact' } : {})
const colors = ['#54e4c2', '#78bfff', '#c4a3ff']
const types = ['AMD64 .run', 'ARM64 .run', 'CLI .deb']
const labels = ['Stars', 'Forks', 'Pull requests', 'Open issues']
const icons = [
  'M10 1l2.7 5.6 6.3.9-4.5 4.4 1 6.2-5.5-3-5.5 3 1-6.2L1 7.5l6.3-.9Z',
  'M5 6a2.3 2.3 0 1 0 0-4.6A2.3 2.3 0 1 0 5 6M15 6a2.3 2.3 0 1 0 0-4.6A2.3 2.3 0 1 0 15 6M10 19a2.3 2.3 0 1 0 0-4.6A2.3 2.3 0 1 0 10 19M5 6v2q0 2 2 2h6q2 0 2-2V6M10 10v4',
  'M4 6a2.2 2.2 0 1 0 0-4.4A2.2 2.2 0 1 0 4 6M4 18a2.2 2.2 0 1 0 0-4.4A2.2 2.2 0 1 0 4 18M4 6v7M16 18a2.2 2.2 0 1 0 0-4.4A2.2 2.2 0 1 0 16 18M16 13V7q0-3-3-3h-3m3-3-3 3 3 3',
  'M10 18a8 8 0 1 0 0-16 8 8 0 1 0 0 16M10 8a2 2 0 1 0 0 4 2 2 0 1 0 0-4'
]
const summary = [total+' downloads', ...counts.map((v,i)=>v+' '+types[i]), ...community.map((v,i)=>v+' '+labels[i])].join(' · ')
let offset=248
const bars = counts.map((n,i) => {
  const width = total ? 560*n/total : 0
  const x=offset
  offset += width
  return `<rect x="${x}" y="35" width="${width}" height="9" fill="${colors[i]}"/>`
}).join('')
const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 840 144" width="840" height="144" role="img" aria-label="${summary}">
<title>${summary}</title>
<rect x=".5" y=".5" width="839" height="143" rx="14" fill="#0e171f" stroke="#2a3c48"/>
<g font-family="system-ui, sans-serif" fill="#f1f6fb">
<text x="28" y="31" fill="#9cb4c4" font-size="12" font-weight="700" letter-spacing="1.5">TOTAL DOWNLOADS</text>
<text x="27" y="73" font-size="37" font-weight="700">${number(total)}</text>
<clipPath id="bar"><rect x="248" y="35" width="560" height="9" rx="4.5"/></clipPath>
<g clip-path="url(#bar)"><rect width="840" height="50" fill="#263643"/>${bars}</g>
${counts.map((v,i)=>`<g transform="translate(${253+i*196} 69)"><circle cy="-5" r="4.5" fill="${colors[i]}"/><text x="13" font-size="15" fill="#c3d3df">${types[i]}<tspan dx="9" font-weight="700" fill="${colors[i]}">${number(v)}</tspan></text></g>`).join('\n')}
<path d="M26 91H814" stroke="#2a3c48"/>
${community.map((v,i)=>`<g transform="translate(${[28,210,394,622][i]} 122)"><path d="${icons[i]}" transform="translate(0,-15)" stroke="#83a1b6" fill="none" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><text x="29" font-size="15" fill="#c3d3df">${labels[i]}<tspan dx="9" font-weight="700" fill="#f1f6fb">${number(v)}</tspan></text></g>`).join('\n')}
</g></svg>\n`
writeFileSync(join(out, 'stats.svg'), svg)
console.log(summary)
