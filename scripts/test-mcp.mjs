// Optional smoke test. Uses the SDK installed alongside XcodeBuildMCP.
import { resolve } from 'node:path'
import { execFileSync } from 'node:child_process'
import { fileURLToPath, pathToFileURL } from 'node:url'

const [, , installation, simulatorId] = process.argv
if (!installation || !simulatorId) {
  throw Error('Usage: node scripts/test-mcp.mjs /path/to/node_modules/xcodebuildmcp UDID')
}
const proxy = fileURLToPath(new URL('../.local/bin/axe-proxy', import.meta.url))
const xc = resolve(installation)
const sdk = pathToFileURL(resolve(xc, '../@modelcontextprotocol/sdk/dist/esm/client') + '/')
const { Client } = await import(new URL('index.js', sdk))
const { StdioClientTransport } = await import(new URL('stdio.js', sdk))

const tree = JSON.parse(execFileSync(proxy, ['describe-ui', '--udid', simulatorId], {encoding: 'utf8'}))
if (tree[0]?.AXLabel !== 'FrameBench') throw Error('Open FrameBench Interaction first')
function session() {
  const [status] = JSON.parse(execFileSync(proxy, ['proxy', 'status', simulatorId], { encoding: 'utf8' }))
  if (!status?.servePID) throw Error('No active AXe Serve session')
  return status
}
const before = session()
const client = new Client({ name: 'FrameBench-Test', version: '1.0.0' })
const transport = new StdioClientTransport({
  command: process.execPath,
  args: [xc + '/build/cli.js', 'mcp'],
  env: {
    ...process.env,
    XCODEBUILDMCP_AXE_PATH: proxy,
    XCODEBUILDMCP_ENABLED_WORKFLOWS: 'simulator,ui-automation',
    XCODEBUILDMCP_SENTRY_DISABLED: 'true',
  },
})

async function call(name, args = {}) {
  const result = await client.callTool({ name, arguments: args })
  const text = result.content.map(x => x.text).join('\n')
  if (result.isError) throw Error(text.slice(0, 500))
  return text
}
try {
  await client.connect(transport)
  const { tools } = await client.listTools()
  const defaults = tools.find(t => /session[-_]set[-_]defaults/.test(t.name))
  if (!defaults) throw Error('No session defaults tool')
  await call(defaults.name, { simulatorId })
  const snap = await call('snapshot_ui')
  const ref = snap.match(/(e\d+)\|tap\|button\|(Open station|Back to stations)\|/)
  if (!ref) throw Error('No FrameBench switch button')
  await call('tap', { elementRef: ref[1] })
  await new Promise(resolve => setTimeout(resolve, 400))
  const after = await call('snapshot_ui')
  const expected = ref[2] === 'Open station' ? 'Back to stations' : 'Open station'
  if (!after.includes(expected)) throw Error('No transition')
  const result = session()
  if (before.servePID !== result.servePID || result.commands - before.commands < 3 ||
      result.failures !== before.failures) {
    throw Error('XcodeBuildMCP did not complete the interaction on the same healthy Serve session')
  }
  console.log('Verified snapshot_ui → tap → snapshot_ui through XcodeBuildMCP on one Serve session')
} finally {
  await client.close()
}
