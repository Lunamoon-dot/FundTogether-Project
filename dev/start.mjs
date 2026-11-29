// One command for the whole local demo: Anvil -> deploy -> web app.
//   npm run dev
// On Windows, Foundry runs inside WSL (distro from FT_WSL_DISTRO, default Ubuntu-24.04).
import { spawn, spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const isWindows = process.platform === 'win32'
const distro = process.env.FT_WSL_DISTRO ?? 'Ubuntu-24.04'
const rpcUrl = 'http://127.0.0.1:8545'
const deployOnly = process.argv.includes('--no-app')

/** Path of the contracts folder as the Foundry shell sees it. */
function contractsDir() {
  const dir = join(root, 'contracts')
  if (!isWindows) return dir
  return '/mnt/' + dir[0].toLowerCase() + dir.slice(2).replaceAll('\\', '/')
}

/** Runs a bash command where Foundry lives. */
function foundry(command, options = {}) {
  const script = `cd '${contractsDir()}' && ${command}`
  return isWindows
    ? ['wsl.exe', ['-d', distro, '--', 'bash', '-lc', script], options]
    : ['bash', ['-lc', script], options]
}

async function rpcReady() {
  try {
    const response = await fetch(rpcUrl, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'eth_chainId', params: [] }),
    })
    return response.ok
  } catch {
    return false
  }
}

function stopAnvil() {
  spawnSync(...foundry('pkill -x anvil || true', { stdio: 'ignore' }))
}

console.log('[1/3] Khởi động Anvil (chain 31337, cổng 8545)…')
stopAnvil()
const anvil = spawn(...foundry('exec anvil --host 0.0.0.0 --chain-id 31337 --accounts 12 --silent', { stdio: 'inherit' }))
let ready = false
for (let i = 0; i < 60 && !ready; i++) {
  await new Promise((done) => setTimeout(done, 500))
  ready = await rpcReady()
}
if (!ready) {
  console.error('Anvil không phản hồi tại ' + rpcUrl)
  stopAnvil()
  process.exit(1)
}

console.log('[2/3] Triển khai hợp đồng và nạp dữ liệu demo…')
const deploy = spawnSync(
  ...foundry('forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast', {
    encoding: 'utf8',
  }),
)
if (deploy.status !== 0) {
  console.error(deploy.stdout, deploy.stderr)
  stopAnvil()
  process.exit(1)
}

const generated = join(root, 'app', 'src', 'generated')
mkdirSync(generated, { recursive: true })
const deployment = JSON.parse(readFileSync(join(root, 'contracts', 'deployments', 'local.json'), 'utf8'))
writeFileSync(
  join(generated, 'deployment.json'),
  JSON.stringify({ ...deployment, rpcUrl, local: true, chainName: 'Chain local', tokenSymbol: 'mUSDC' }, null, 2),
)
const abi = {}
for (const name of ['CampaignEscrow', 'JudgeCourt', 'MockUSDC']) {
  const artifact = join(root, 'contracts', 'out', `${name}.sol`, `${name}.json`)
  abi[name] = JSON.parse(readFileSync(artifact, 'utf8')).abi
}
writeFileSync(join(generated, 'abi.json'), JSON.stringify(abi))
console.log(`      escrow ${deployment.escrow}\n      court  ${deployment.court}\n      token  ${deployment.token}`)

if (deployOnly) {
  console.log('Chain đang chạy. Nhấn Ctrl+C để dừng.')
} else {
  console.log('[3/3] Khởi động giao diện web…')
  const app = join(root, 'app')
  if (!existsSync(join(app, 'node_modules'))) {
    spawnSync('npm install', { cwd: app, stdio: 'inherit', shell: true })
  }
  const vite = spawn('npm run vite', { cwd: app, stdio: 'inherit', shell: true })
  vite.on('exit', () => shutdown())
}

function shutdown() {
  stopAnvil()
  anvil.kill()
  process.exit(0)
}
process.on('SIGINT', shutdown)
process.on('SIGTERM', shutdown)
