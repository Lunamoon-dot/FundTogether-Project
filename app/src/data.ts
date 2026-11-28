// Reads the whole protocol state straight from the chain. No server, no index.
import { useCallback, useEffect, useRef, useState } from 'react'
import { formatUnits, parseUnits, type Address, type Hex } from 'viem'
import { abis, addresses, publicClient } from './chain'

export const CampaignState = { FUNDING: 1, ACTIVE: 2, COMPLETED: 3, REFUNDING: 4 } as const
export const MilestoneState = { AWAITING: 0, IN_REVIEW: 1, PAID: 2 } as const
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
  judgeFee: bigint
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
  pool: Address[]
  judgeBond: bigint
  minContribution: bigint
  me: { address: Address; token: bigint; inPool: boolean; seatedCase: bigint; courtBalance: bigint }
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

export async function loadSnapshot(me: Address): Promise<Snapshot> {
  const [block, campaignCount, caseCount, poolSize, judgeBond, minContribution] = await Promise.all([
    publicClient.getBlock(),
    read(escrow, 'campaignCount'),
    read(court, 'caseCount'),
    read(court, 'poolSize'),
    read(court, 'judgeBond'),
    read(escrow, 'minContribution'),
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

  const cases = await Promise.all(
    range(caseCount).map(async (id): Promise<Case> => ({ id, ...(await read(court, 'getCase', [id])) })),
  )
  const pool = (await Promise.all(
    range(poolSize).map((i) => read(court, 'poolAt', [i - 1n])),
  )) as Address[]
  const [token, inPool, seatedCase, courtBalance] = await Promise.all([
    publicClient.readContract({ address: addresses.token, abi: abis.token, functionName: 'balanceOf', args: [me] }),
    read(court, 'inPool', [me]),
    read(court, 'seatedCase', [me]),
    read(court, 'balanceOf', [me]),
  ])

  return {
    now: block.timestamp,
    campaigns,
    cases,
    pool,
    judgeBond,
    minContribution,
    me: { address: me, token: token as bigint, inPool, seatedCase, courtBalance },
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
        setError('Không đọc được chain tại 127.0.0.1:8545. Hãy chạy `npm run dev` ở thư mục gốc.')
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
  const current = cases.find((c) => c.id === milestone.caseId)
  if (!current) return false
  if (current.state === CaseState.DRAWING) return now >= current.drawDeadline
  return current.state === CaseState.SEATED && (current.reveals === 3 || now >= current.revealDeadline)
}
