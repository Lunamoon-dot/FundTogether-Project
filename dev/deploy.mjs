// Deploys to a public chain, or points the web app at an existing public deployment.
//   npm run deploy -- arc-testnet <keystore-account>   deploy, then configure the app
//   npm run deploy -- arc-testnet --use                configure the app from deployments/arc-testnet.json
//
// The signer is a Foundry keystore account (create one with `cast wallet import <name> --interactive`
// inside WSL). Its password is typed into the forge prompt; no key is ever read by this script.
import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const USDC = 1_000_000
const DAY = 86400
const NETWORKS = {
  'arc-testnet': {
    chainId: 5042002,
    chainName: 'Arc Testnet',
    rpcUrl: 'https://rpc.testnet.arc.io',
    explorer: 'https://testnet.arcscan.app',
    // On Arc, USDC is the gas token (18 decimals natively) and is also exposed as an ERC-20
    // with 6 decimals at this address. The contracts only ever use the ERC-20 interface.
    token: '0x3600000000000000000000000000000000000000',
    tokenSymbol: 'USDC',
    nativeCurrency: { name: 'USDC', symbol: 'USDC', decimals: 18 },
    params: {
      FT_MIN_CONTRIBUTION: 1 * USDC,
      FT_STAKE_FLOOR: 20 * USDC,
      FT_STAKE_RATE_BPS: 500,
      FT_STAKE_MATURITY: 1 * DAY,
      FT_CORRECTION_WINDOW: 3 * DAY,
      FT_APPEAL_WINDOW: 2 * DAY,
      FT_DEPOSIT_BPS: 1000,
      FT_DRAW_WINDOW: 1 * DAY,
      FT_COMMIT_WINDOW: 1 * DAY,
      FT_REVEAL_WINDOW: 1 * DAY,
    },
  },
}

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const [name, account] = process.argv.slice(2)
const network = NETWORKS[name]
if (!network || !account) {
  console.error(`Cách dùng: npm run deploy -- <${Object.keys(NETWORKS).join('|')}> <tên-keystore | --use>`)
  process.exit(1)
}

const isWindows = process.platform === 'win32'
const contracts = join(root, 'contracts')
const wslPath = isWindows ? '/mnt/' + contracts[0].toLowerCase() + contracts.slice(2).replaceAll('\\', '/') : contracts
function forge(command) {
  const script = `cd '${wslPath}' && ${command}`
  const args = isWindows
    ? ['wsl.exe', ['-d', process.env.FT_WSL_DISTRO ?? 'Ubuntu-24.04', '--', 'bash', '-lc', script]]
    : ['bash', ['-lc', script]]
  return spawnSync(...args, { stdio: 'inherit' }).status === 0
}

const record = join(root, 'deployments', `${name}.json`)
if (account === '--use') {
  if (!existsSync(record)) {
    console.error(`Chưa có ${record}. Hãy triển khai trước.`)
    process.exit(1)
  }
  if (!forge('forge build')) process.exit(1)
} else {
  const env = Object.entries({ FT_TOKEN: network.token, ...network.params })
    .map(([key, value]) => `${key}=${value}`)
    .join(' ')
  console.log(`Triển khai lên ${network.chainName} bằng keystore "${account}"…`)
  const ok = forge(
    `${env} forge script script/DeployPublic.s.sol --rpc-url ${network.rpcUrl} --account '${account}' --broadcast`,
  )
  if (!ok) process.exit(1)
  const deployed = JSON.parse(readFileSync(join(contracts, 'deployments', `${network.chainId}.json`), 'utf8'))
  mkdirSync(dirname(record), { recursive: true })
  writeFileSync(record, JSON.stringify({ network: name, ...deployed, params: network.params }, null, 2) + '\n')
  console.log(`Đã ghi ${record}. Hãy commit tệp này: nó là địa chỉ chính thức của bản triển khai.`)
}

const deployed = JSON.parse(readFileSync(record, 'utf8'))
const generated = join(root, 'app', 'src', 'generated')
mkdirSync(generated, { recursive: true })
writeFileSync(
  join(generated, 'deployment.json'),
  JSON.stringify(
    {
      chainId: network.chainId,
      rpcUrl: network.rpcUrl,
      token: deployed.token,
      escrow: deployed.escrow,
      court: deployed.court,
      local: false,
      chainName: network.chainName,
      explorer: network.explorer,
      tokenSymbol: network.tokenSymbol,
      nativeCurrency: network.nativeCurrency,
    },
    null,
    2,
  ),
)
const abi = {}
for (const contract of ['CampaignEscrow', 'JudgeCourt', 'MockUSDC']) {
  abi[contract] = JSON.parse(readFileSync(join(contracts, 'out', `${contract}.sol`, `${contract}.json`), 'utf8')).abi
}
writeFileSync(join(generated, 'abi.json'), JSON.stringify(abi))
console.log(`Giao diện đã trỏ tới ${network.chainName}:\n  escrow ${deployed.escrow}\n  court  ${deployed.court}`)
console.log('Chạy `npm run app` để mở giao diện, hoặc `npm run build` để đóng gói.')
