// Everything that talks to the chain: clients, accounts, sending transactions.
// Two modes, chosen by the deployment file: a local Anvil chain with its public demo
// accounts, or a public chain where the visitor's own browser wallet signs.
import {
  BaseError,
  ContractFunctionRevertedError,
  createPublicClient,
  createWalletClient,
  custom,
  defineChain,
  getAddress,
  http,
  keccak256,
  maxUint256,
  type Abi,
  type Address,
  type Hex,
  type TransactionReceipt,
} from 'viem'
import { mnemonicToAccount } from 'viem/accounts'
import abiJson from './generated/abi.json'
import deploymentJson from './generated/deployment.json'

type Deployment = {
  chainId: number
  rpcUrl: string
  token: string
  escrow: string
  court: string
  local?: boolean
  chainName?: string
  explorer?: string
  tokenSymbol?: string
  nativeCurrency?: { name: string; symbol: string; decimals: number }
}
const deployment = deploymentJson as Deployment

export const isLocal = deployment.local !== false
export const SYMBOL = deployment.tokenSymbol ?? 'mUSDC'
export const chainName = deployment.chainName ?? 'Chain local'
export const explorer = deployment.explorer ?? ''

export const addresses = {
  token: deployment.token as Address,
  escrow: deployment.escrow as Address,
  court: deployment.court as Address,
}

export const abis = {
  escrow: abiJson.CampaignEscrow as Abi,
  court: abiJson.JudgeCourt as Abi,
  token: abiJson.MockUSDC as Abi,
}

const chain = defineChain({
  id: deployment.chainId,
  name: chainName,
  nativeCurrency: deployment.nativeCurrency ?? { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [deployment.rpcUrl] } },
  blockExplorers: explorer ? { default: { name: 'Explorer', url: explorer } } : undefined,
})
const transport = http(deployment.rpcUrl)

export const publicClient = createPublicClient({ chain, transport, pollingInterval: isLocal ? 1000 : 4000 })

/** Anvil's public test mnemonic. These keys are known to everyone and only work locally. */
const MNEMONIC = 'test test test test test test test test test test test junk'
const LABELS = [
  'Ví 0',
  'Creator',
  'Backer A',
  'Backer B',
  'Backer C',
  'Judge 1',
  'Judge 2',
  'Judge 3',
  'Judge 4',
  'Judge 5',
  'Judge 6',
  'Judge 7',
  'Judge 8',
  'Judge 9',
  'Judge 10',
  'Judge 11',
  'Judge 12',
  'Judge 13',
  'Judge 14',
  'Judge 15',
]

export const demoAccounts = isLocal
  ? LABELS.map((label, addressIndex) => {
      const account = mnemonicToAccount(MNEMONIC, { addressIndex })
      return { label, account, address: account.address }
    })
  : []

export const short = (address: string) => `${address.slice(0, 6)}…${address.slice(-4)}`

export function labelOf(address: Address | string): string {
  const found = demoAccounts.find((a) => a.address.toLowerCase() === address.toLowerCase())
  return found ? found.label : short(address)
}

// ---- browser wallet (public chains) ------------------------------------------------------

type Provider = {
  request(args: { method: string; params?: unknown }): Promise<unknown>
  on?(event: string, handler: (payload: never) => void): void
  removeListener?(event: string, handler: (payload: never) => void): void
}
const provider = (): Provider | undefined => (window as unknown as { ethereum?: Provider }).ethereum

/** Asks the wallet for an account. Shows the wallet's own permission prompt. */
export async function connectWallet(): Promise<Address> {
  const wallet = provider()
  if (!wallet) throw new Error('Không tìm thấy ví trong trình duyệt. Hãy cài một ví như MetaMask rồi tải lại trang.')
  try {
    const accounts = (await wallet.request({ method: 'eth_requestAccounts' })) as string[]
    if (!accounts.length) throw new Error('Ví không cấp tài khoản nào.')
    return getAddress(accounts[0])
  } catch (error) {
    throw new Error(explain(error))
  }
}

/** The account already authorised for this site, without prompting. */
export async function connectedWallet(): Promise<Address | null> {
  const accounts = ((await provider()?.request({ method: 'eth_accounts' })) ?? []) as string[]
  return accounts.length ? getAddress(accounts[0]) : null
}

export function watchWallet(onChange: (account: Address | null) => void): () => void {
  const wallet = provider()
  if (!wallet?.on) return () => {}
  const handler = ((accounts: string[]) => onChange(accounts.length ? getAddress(accounts[0]) : null)) as never
  wallet.on('accountsChanged', handler)
  return () => wallet.removeListener?.('accountsChanged', handler)
}

/** Makes the wallet point at the chain the contracts live on, adding it when unknown. */
async function ensureChain(wallet: Provider) {
  const current = Number((await wallet.request({ method: 'eth_chainId' })) as string)
  if (current === chain.id) return
  const chainId = `0x${chain.id.toString(16)}`
  try {
    await wallet.request({ method: 'wallet_switchEthereumChain', params: [{ chainId }] })
  } catch (error) {
    if ((error as { code?: number }).code !== 4902) throw error
    await wallet.request({
      method: 'wallet_addEthereumChain',
      params: [
        {
          chainId,
          chainName: chain.name,
          nativeCurrency: chain.nativeCurrency,
          rpcUrls: [deployment.rpcUrl],
          blockExplorerUrls: explorer ? [explorer] : [],
        },
      ],
    })
  }
}

async function signer(from: Address) {
  if (isLocal) {
    const demo = demoAccounts.find((a) => a.address === from)
    if (!demo) throw new Error('Không tìm thấy tài khoản')
    return { account: demo.account, wallet: createWalletClient({ account: demo.account, chain, transport }) }
  }
  const injected = provider()
  if (!injected) throw new Error('Không tìm thấy ví trong trình duyệt.')
  await ensureChain(injected)
  return { account: from, wallet: createWalletClient({ account: from, chain, transport: custom(injected) }) }
}

type Call = { to: keyof typeof addresses; fn: string; args?: readonly unknown[] }

/** Simulates, sends and waits for one transaction. Returns its receipt. */
export async function send(from: Address, call: Call): Promise<TransactionReceipt> {
  try {
    const { account, wallet } = await signer(from)
    const { request } = await publicClient.simulateContract({
      account,
      address: addresses[call.to],
      abi: abis[call.to],
      functionName: call.fn,
      args: call.args ?? [],
    })
    const hash = await wallet.writeContract(request as never)
    const receipt = await publicClient.waitForTransactionReceipt({ hash })
    if (receipt.status !== 'success') throw new Error('Giao dịch bị revert')
    // A local chain only mines when asked; a live one keeps moving. A case's seed is the hash
    // of the block that opened it and is readable from the next block on.
    if (isLocal) await publicClient.request({ method: 'evm_mine' as never, params: [] as never })
    return receipt
  } catch (error) {
    throw new Error(explain(error))
  }
}

/** Approves the spender once, when the current allowance is too small. */
export async function ensureAllowance(owner: Address, spender: 'escrow' | 'court', amount: bigint) {
  const allowance = (await publicClient.readContract({
    address: addresses.token,
    abi: abis.token,
    functionName: 'allowance',
    args: [owner, addresses[spender]],
  })) as bigint
  if (allowance < amount) {
    await send(owner, { to: 'token', fn: 'approve', args: [addresses[spender], maxUint256] })
  }
}

/** Local chain only: move the clock forward and mine a block. */
export async function advanceTime(seconds: number) {
  await publicClient.request({ method: 'evm_increaseTime' as never, params: [seconds] as never })
  await publicClient.request({ method: 'evm_mine' as never, params: [] as never })
}

const ERRORS: Record<string, string> = {
  InvalidTerms: 'Điều khoản không hợp lệ (kiểm tra ngân sách, phí Judge, thời hạn).',
  WrongState: 'Thao tác không hợp lệ ở trạng thái hiện tại.',
  FundingClosed: 'Đã hết hạn gọi vốn.',
  ContributionTooSmall: 'Số tiền góp nhỏ hơn mức tối thiểu.',
  GoalExceeded: 'Số tiền góp vượt phần còn thiếu của goal.',
  NotCreator: 'Chỉ creator của campaign mới làm được việc này.',
  SubmissionClosed: 'Đã quá hạn nộp bằng chứng.',
  NothingToSettle: 'Chưa có gì để chốt: chưa tới hạn, hoặc tòa chưa xong.',
  NothingToClaim: 'Không có khoản nào để nhận.',
  AppealClosed: 'Đã hết hạn kháng cáo.',
  InvalidReason: 'Cần ghi lý do cho phiếu của bạn (tối đa 2.048 byte).',
  ZeroAmount: 'Số tiền phải lớn hơn 0.',
  StakeLocked: 'Bạn đang giữ một ghế nên tiền cọc đang bị khóa.',
  InsufficientStake: 'Số rút lớn hơn phần tiền cọc bạn được rút (phần đứng sau phiếu PASS còn trong hạn kháng cáo bị giữ lại).',
  WrongCaseState: 'Vụ xét này đã đóng.',
  DrawClosed: 'Đã hết hạn nhận ghế.',
  SeedUnavailable: 'Chưa có số ngẫu nhiên cho vụ xét này: chờ block kế tiếp, hoặc đã quá muộn để chốt.',
  AlreadySeated: 'Bạn đang giữ ghế ở một vụ xét.',
  StakeTooLow: 'Tiền cọc của bạn thấp hơn mức vụ này yêu cầu.',
  StakeTooRecent: 'Tiền cọc của bạn được nạp quá gần lúc vụ này mở nên chưa được tính.',
  Conflicted: 'Bạn không được xét vụ này: là creator, backer, hoặc đã ngồi tòa trước của nó.',
  TicketTooHigh: 'Vé của bạn không tốt hơn ba vé đang giữ ghế.',
  CourtNotSeated: 'Tòa chưa được lập: chờ hết hạn nhận ghế và đủ ba ghế.',
  NotSeated: 'Ví này không ngồi tòa của vụ xét này.',
  CommitClosed: 'Đã hết hạn commit.',
  AlreadyCommitted: 'Bạn đã commit rồi.',
  RevealNotOpen: 'Chưa tới lúc reveal: chờ đủ ba commit hoặc hết hạn commit.',
  RevealClosed: 'Đã hết hạn reveal.',
  AlreadyRevealed: 'Bạn đã reveal rồi.',
  NothingCommitted: 'Bạn chưa commit nên không reveal được.',
  CommitmentMismatch: 'Phiếu hoặc salt không khớp với commitment.',
  NothingToWithdraw: 'Không có số dư để rút.',
}

function explain(error: unknown): string {
  if (error instanceof BaseError) {
    const reverted = error.walk((e) => e instanceof ContractFunctionRevertedError)
    if (reverted instanceof ContractFunctionRevertedError) {
      const name = reverted.data?.errorName ?? ''
      return ERRORS[name] ?? `Hợp đồng từ chối: ${name || reverted.shortMessage}`
    }
    return /user rejected|denied/i.test(error.shortMessage) ? 'Bạn đã từ chối trong ví.' : error.shortMessage
  }
  if ((error as { code?: number })?.code === 4001) return 'Bạn đã từ chối trong ví.'
  return error instanceof Error ? error.message : String((error as { message?: string })?.message ?? error)
}

/**
 * A Judge's salt for one case, derived from a signature over a fixed message. Nothing is
 * stored: the same wallet reproduces the same salt on any device, so a cleared browser cannot
 * cost a Judge their bond. Wallets that sign non-deterministically (some smart-contract
 * wallets) cannot be used to judge.
 */
export async function voteSalt(caseId: bigint, judge: Address): Promise<Hex> {
  const message = [
    'FundTogether: khóa bí mật cho phiếu của tôi.',
    'Chỉ ký thông điệp này trên trang FundTogether; ai có chữ ký này sẽ đọc được phiếu kín của bạn.',
    `Chain ${chain.id} · tòa ${addresses.court} · vụ xét ${caseId}`,
  ].join('\n')
  try {
    const { account, wallet } = await signer(judge)
    return keccak256(await wallet.signMessage({ account, message }))
  } catch (error) {
    throw new Error(explain(error))
  }
}
