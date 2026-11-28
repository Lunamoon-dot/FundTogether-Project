// Everything that talks to the chain: clients, demo accounts, sending transactions.
import {
  BaseError,
  ContractFunctionRevertedError,
  createPublicClient,
  createWalletClient,
  http,
  maxUint256,
  type Abi,
  type Address,
  type Hex,
} from 'viem'
import { mnemonicToAccount } from 'viem/accounts'
import { foundry } from 'viem/chains'
import abiJson from './generated/abi.json'
import deployment from './generated/deployment.json'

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

const chain = { ...foundry, id: deployment.chainId }
const transport = http(deployment.rpcUrl)

export const publicClient = createPublicClient({ chain, transport, pollingInterval: 1000 })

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
]

export const demoAccounts = LABELS.map((label, addressIndex) => {
  const account = mnemonicToAccount(MNEMONIC, { addressIndex })
  return { label, account, address: account.address }
})

export function labelOf(address: Address | string): string {
  const found = demoAccounts.find((a) => a.address.toLowerCase() === address.toLowerCase())
  return found ? found.label : `${address.slice(0, 6)}…${address.slice(-4)}`
}

type Call = { to: keyof typeof addresses; fn: string; args?: readonly unknown[] }

/** Simulates, sends and waits for one transaction from a demo account. */
export async function send(from: Address, call: Call): Promise<void> {
  const demo = demoAccounts.find((a) => a.address === from)
  if (!demo) throw new Error('Không tìm thấy tài khoản')
  const wallet = createWalletClient({ account: demo.account, chain, transport })
  try {
    const { request } = await publicClient.simulateContract({
      account: demo.account,
      address: addresses[call.to],
      abi: abis[call.to],
      functionName: call.fn,
      args: call.args ?? [],
    })
    const hash = await wallet.writeContract(request)
    const receipt = await publicClient.waitForTransactionReceipt({ hash })
    if (receipt.status !== 'success') throw new Error('Giao dịch bị revert')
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
  AlreadyJudge: 'Ví này đã ở trong pool hoặc đang ngồi tòa.',
  NotInPool: 'Ví này không ở trong pool (hoặc đang ngồi tòa).',
  DrawClosed: 'Đã quá hạn bốc tòa.',
  NotEnoughEligibleJudges: 'Chưa chọn được 3 Judge hợp lệ. Thử lại, hoặc cần thêm Judge trong pool.',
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
    return error.shortMessage
  }
  return error instanceof Error ? error.message : String(error)
}

/** A Judge's salt for one case, kept in this browser so the vote can be revealed later. */
export function voteSecret(caseId: bigint, judge: Address) {
  const key = `ft:vote:${addresses.court}:${caseId}:${judge}`
  return {
    load(): { vote: number; salt: Hex } | null {
      const raw = localStorage.getItem(key)
      return raw ? JSON.parse(raw) : null
    },
    save(vote: number, salt: Hex) {
      localStorage.setItem(key, JSON.stringify({ vote, salt }))
    },
  }
}
