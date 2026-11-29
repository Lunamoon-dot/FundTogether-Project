// Reads the whole protocol state straight from the chain. No server, no index.
import { useCallback, useEffect, useRef, useState } from 'react'
import { formatUnits, parseUnits, type Address, type Hex } from 'viem'
import { abis, addresses, publicClient } from './chain'

export const CampaignState = { FUNDING: 1, ACTIVE: 2, COMPLETED: 3, REFUNDING: 4 } as const
export const MilestoneState = { AWAITING: 0, IN_REVIEW: 1, PAID: 2, APPEALABLE: 3 } as const
/** Derived from the contract's OPEN/CLOSED and the clock: claiming seats, voting, closed. */
export const CaseState = { DRAWING: 1, SEATED: 2, CLOSED: 3 } as const
export const Vote = { NONE: 0, PASS: 1, FAIL: 2 } as const
export const Outcome = { NONE: 0, PASS: 1, FAIL: 2, VOID: 3 } as const

export type Terms = {
  title: string
  summary: string
  category: string
  links: string[]
  milestones: { title: string; criteria: string[] }[]
}
export type EvidenceItem = { type: string; url: string; ref?: string }
export type Evidence = { note: string; items: EvidenceItem[] }
export type Submission = { milestoneId: number; submission: number; caseId: bigint; evidence: Evidence }

export type Milestone = {
  budget: bigint
  fee: bigint
  onAppeal: boolean
  ruling: number
  appellant: Address
  submitWindow: bigint
  deadline: bigint
  state: number
  submissions: number
  courts: number
  fees: bigint
  caseId: bigint
  evidenceHash: Hex
}
export type Campaign = {
  id: bigint
  creator: Address
  state: number
  endReason: number
  fundingDeadline: bigint
  current: number
  goal: bigint
  feeBps: bigint
  raised: bigint
  creatorCredited: bigint
  creatorWithdrawn: bigint
  judgePaid: bigint
  refundPool: bigint
  refunded: bigint
  milestones: Milestone[]
  terms: Terms
  submissions: Submission[]
  myContribution: bigint
  myRefundClaimed: boolean
}
export type Case = {
  id: bigint
  campaignId: bigint
  milestoneId: bigint
  fee: bigint
  excludedCaseId: bigint
  requiredStake: bigint
  seed: Hex
  seats: number
  tickets: bigint[]
  openedAt: bigint
  /** This account's ticket, once the seed is fixed; lower is better. */
  myTicket: bigint | null
  /** Public reasons given at reveal, by seat; empty until that seat reveals. */
  reasons: string[]
  /** True for the court that hears an appeal (and its re-formed replacement). */
  isAppeal: boolean
  state: number
  outcome: number
  drawDeadline: bigint
  commitDeadline: bigint
  revealDeadline: bigint
  commits: number
  reveals: number
  judges: Address[]
  commitments: Hex[]
  votes: number[]
}
export type Snapshot = {
  now: bigint
  campaigns: Campaign[]
  cases: Case[]
  judgeCount: bigint
  stakeFloor: bigint
  stakeRateBps: bigint
  stakeMaturity: bigint
  appealWindow: bigint
  minContribution: bigint
  me: {
    address: Address
    token: bigint
    stake: bigint
    stakedSince: bigint
    seatedCase: bigint
    courtBalance: bigint
    bondCredit: bigint
  }
}

const escrow = { address: addresses.escrow, abi: abis.escrow } as const
const court = { address: addresses.court, abi: abis.court } as const
const read = (target: typeof escrow | typeof court, functionName: string, args: unknown[] = []) =>
  publicClient.readContract({ ...target, functionName, args }) as Promise<any>

function parseJson<T>(text: string, fallback: T): T {
  try {
    return { ...fallback, ...JSON.parse(text) }
  } catch {
    return fallback
  }
}

const range = (count: bigint | number) => Array.from({ length: Number(count) }, (_, i) => BigInt(i + 1))

/**
 * The escrow's logs in one block. Terms and evidence text live only in event logs; the
 * contract records which blocks hold them, so nothing ever scans the chain. A mined block
 * does not change, so each one is fetched once.
 */
const logCache = new Map<bigint, Promise<any[]>>()
function escrowLogsAt(blockNumber: bigint): Promise<any[]> {
  let logs = logCache.get(blockNumber)
  if (!logs) {
    logs = publicClient.getContractEvents({ ...escrow, fromBlock: blockNumber, toBlock: blockNumber })
    logs.catch(() => logCache.delete(blockNumber))
    logCache.set(blockNumber, logs)
  }
  return logs
}

const courtLogCache = new Map<bigint, Promise<any[]>>()
function courtLogsAt(blockNumber: bigint): Promise<any[]> {
  let logs = courtLogCache.get(blockNumber)
  if (!logs) {
    logs = publicClient.getContractEvents({ ...court, fromBlock: blockNumber, toBlock: blockNumber })
    logs.catch(() => courtLogCache.delete(blockNumber))
    courtLogCache.set(blockNumber, logs)
  }
  return logs
}

export async function loadSnapshot(me: Address): Promise<Snapshot> {
  const [block, campaignCount, caseCount, judgeCount, stakeFloor, stakeRateBps, stakeMaturity, minContribution, appealWindow] =
    await Promise.all([
    publicClient.getBlock(),
    read(escrow, 'campaignCount'),
    read(court, 'caseCount'),
    read(court, 'judgeCount'),
    read(court, 'stakeFloor'),
    read(court, 'stakeRateBps'),
    read(court, 'stakeMaturity'),
    read(escrow, 'minContribution'),
    read(escrow, 'appealWindow'),
  ])

  const campaigns = await Promise.all(
    range(campaignCount).map(async (id): Promise<Campaign> => {
      const [campaign, milestones, myContribution, myRefundClaimed, textBlocks] = await Promise.all([
        read(escrow, 'getCampaign', [id]),
        read(escrow, 'getMilestones', [id]),
        read(escrow, 'contributionOf', [id, me]),
        read(escrow, 'refundClaimed', [id, me]),
        read(escrow, 'textBlocks', [id]),
      ])
      const logs = (await Promise.all((textBlocks as bigint[]).map(escrowLogsAt)))
        .flat()
        .filter((log: any) => log.args.campaignId === id)
      const created = logs.filter((log: any) => log.eventName === 'CampaignCreated')
      const submitted = logs.filter((log: any) => log.eventName === 'EvidenceSubmitted')
      const createdLog = created.find((log: any) => log.args.campaignId === id) as any
      const terms = parseJson<Terms>(createdLog?.args.terms ?? '', {
        title: `Campaign #${id}`,
        summary: '',
        category: 'OTHER',
        links: [],
        milestones: [],
      })
      const submissions = (submitted as any[])
        .filter((log) => log.args.campaignId === id)
        .map((log) => ({
          milestoneId: Number(log.args.milestoneId),
          submission: Number(log.args.submission),
          caseId: log.args.caseId as bigint,
          evidence: parseJson<Evidence>(log.args.evidence, { note: log.args.evidence, items: [] }),
        }))
      return { id, ...campaign, milestones, terms, submissions, myContribution, myRefundClaimed }
    }),
  )

  const ZERO_SEED = `0x${'0'.repeat(64)}`
  const cases = await Promise.all(
    range(caseCount).map(async (id): Promise<Case> => {
      const raw = await read(court, 'getCase', [id])
      const seated = raw.seats === 3 && block.timestamp >= raw.drawDeadline
      const state = raw.state === 2 ? CaseState.CLOSED : seated ? CaseState.SEATED : CaseState.DRAWING
      const claimable = raw.state === 1 && block.timestamp < raw.drawDeadline && raw.seed !== ZERO_SEED
      const myTicket = claimable ? ((await read(court, 'ticketOf', [id, me])) as bigint) : null
      const reasons = await Promise.all(
        (raw.revealBlocks as bigint[]).map(async (blockNumber, seat) => {
          if (blockNumber === 0n) return ''
          const logs = await courtLogsAt(blockNumber)
          const log = logs.find(
            (l: any) => l.eventName === 'VoteRevealed' && l.args.caseId === id && l.args.judge === raw.judges[seat],
          )
          return (log?.args.reason as string) ?? ''
        }),
      )
      return {
        id,
        ...raw,
        tickets: [...raw.tickets],
        judges: [...raw.judges],
        state,
        myTicket,
        reasons,
        isAppeal: false,
      }
    }),
  )
  // A court that follows a void one inherits its level; one that follows a ruling hears the appeal.
  for (const c of cases) {
    const previous = cases.find((x) => x.id === c.excludedCaseId)
    if (previous) c.isAppeal = previous.outcome === Outcome.VOID ? previous.isAppeal : true
  }
  const [token, stake, stakedSince, seatedCase, courtBalance, bondCredit] = await Promise.all([
    publicClient.readContract({ address: addresses.token, abi: abis.token, functionName: 'balanceOf', args: [me] }),
    read(court, 'stakeOf', [me]),
    read(court, 'stakedSince', [me]),
    read(court, 'seatedCase', [me]),
    read(court, 'balanceOf', [me]),
    read(escrow, 'bondCredit', [me]),
  ])

  return {
    now: block.timestamp,
    campaigns,
    cases,
    judgeCount,
    stakeFloor,
    stakeRateBps,
    stakeMaturity,
    appealWindow: BigInt(appealWindow),
    minContribution,
    me: { address: me, token: token as bigint, stake, stakedSince: BigInt(stakedSince), seatedCase, courtBalance, bondCredit },
  }
}

/** Keeps a snapshot fresh: reloads on every new block and whenever `refresh` is called. */
export function useSnapshot(me: Address) {
  const [snapshot, setSnapshot] = useState<Snapshot | null>(null)
  const [error, setError] = useState<string | null>(null)
  const latest = useRef(0)

  const refresh = useCallback(async () => {
    const ticket = ++latest.current
    try {
      const next = await loadSnapshot(me)
      if (ticket === latest.current) {
        setSnapshot(next)
        setError(null)
      }
    } catch (cause) {
      if (ticket === latest.current) {
        setError('Không đọc được chain. Kiểm tra kết nối mạng, hoặc chạy `npm run dev` nếu đang dùng chain local.')
        console.error(cause)
      }
    }
  }, [me])

  useEffect(() => {
    refresh()
    return publicClient.watchBlockNumber({ onBlockNumber: () => refresh() })
  }, [refresh])

  return { snapshot, error, refresh }
}

// ---------------------------------------------------------------- formatting

export const usdc = (value: bigint) =>
  Number(formatUnits(value, 6)).toLocaleString('vi-VN', { maximumFractionDigits: 2 })

export const parseUsdc = (text: string) => parseUnits(text.replace(',', '.').trim() || '0', 6)

export function timeLeft(now: bigint, deadline: bigint): string {
  const seconds = Number(deadline - now)
  if (seconds <= 0) return 'đã hết hạn'
  const days = Math.floor(seconds / 86400)
  const hours = Math.floor((seconds % 86400) / 3600)
  const minutes = Math.floor((seconds % 3600) / 60)
  if (days > 0) return `còn ${days} ngày ${hours} giờ`
  if (hours > 0) return `còn ${hours} giờ ${minutes} phút`
  return `còn ${Math.max(minutes, 1)} phút`
}

export const END_REASONS = [
  '',
  'Không gọi đủ vốn',
  'Creator không nộp bằng chứng đúng hạn',
  'Milestone bị phán FAIL hai lần',
  'Tòa vô hiệu hai lần (lỗi thủ tục, không phải lỗi của creator)',
]

/** Whether `settle` would do something for this campaign right now. */
export function canSettle(campaign: Campaign, cases: Case[], now: bigint): boolean {
  if (campaign.state === CampaignState.FUNDING) return now >= campaign.fundingDeadline
  if (campaign.state !== CampaignState.ACTIVE) return false
  const milestone = campaign.milestones[campaign.current]
  if (milestone.state === MilestoneState.AWAITING) return now >= milestone.deadline
  if (milestone.state === MilestoneState.APPEALABLE) return now >= milestone.deadline
  const current = cases.find((c) => c.id === milestone.caseId)
  if (!current) return false
  if (current.state === CaseState.DRAWING) return now >= current.drawDeadline // fewer than three seats: void
  return current.state === CaseState.SEATED && (current.reveals === 3 || now >= current.revealDeadline)
}

/** Stake each Judge must hold to sit on a case about this much money. */
export function requiredStake(snap: Snapshot, value: bigint): bigint {
  const byValue = (value * snap.stakeRateBps + 9999n) / 10000n
  return byValue > snap.stakeFloor ? byValue : snap.stakeFloor
}

/** Why this account cannot claim a seat on the case right now, or null when it can. */
export function claimBlocker(snap: Snapshot, c: Case, campaign: Campaign | undefined): string | null {
  const me = snap.me
  if (me.seatedCase !== 0n) return me.seatedCase === c.id ? 'Bạn đang giữ một ghế ở vụ này.' : 'Bạn đang giữ ghế ở một vụ khác.'
  if (me.stake < c.requiredStake) return 'Tiền cọc của bạn thấp hơn mức vụ này yêu cầu.'
  if (me.stakedSince + snap.stakeMaturity > c.openedAt) return 'Tiền cọc của bạn được nạp quá gần lúc vụ này mở.'
  if (campaign && (campaign.creator === me.address || campaign.myContribution > 0n)) {
    return 'Bạn là creator hoặc backer của campaign này.'
  }
  for (let id = c.excludedCaseId; id !== 0n; ) {
    const previous = snap.cases.find((x) => x.id === id)
    if (!previous) break
    if (previous.judges.slice(0, previous.seats).includes(me.address)) return 'Bạn đã ngồi một tòa trước của vụ này.'
    id = previous.excludedCaseId
  }
  if (c.myTicket !== null && c.seats === 3 && c.myTicket >= c.tickets.reduce((a, b) => (a > b ? a : b))) {
    return 'Vé của bạn không tốt hơn ba vé đang giữ ghế.'
  }
  return null
}
