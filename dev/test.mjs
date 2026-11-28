// Runs the contract tests where Foundry lives (WSL on Windows).
import { spawnSync } from 'node:child_process'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const dir = join(resolve(dirname(fileURLToPath(import.meta.url)), '..'), 'contracts')
const isWindows = process.platform === 'win32'
const path = isWindows ? '/mnt/' + dir[0].toLowerCase() + dir.slice(2).replaceAll('\\', '/') : dir
const script = `cd '${path}' && forge test`
const result = isWindows
  ? spawnSync('wsl.exe', ['-d', process.env.FT_WSL_DISTRO ?? 'Ubuntu-24.04', '--', 'bash', '-lc', script], { stdio: 'inherit' })
  : spawnSync('bash', ['-lc', script], { stdio: 'inherit' })
process.exit(result.status ?? 1)
