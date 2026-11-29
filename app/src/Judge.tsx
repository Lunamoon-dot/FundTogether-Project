import { useState } from 'react'
import type { Ctx } from './App'
import { CaseBox, Criteria, EvidenceView } from './Campaign'
import { keccak256, toBytes } from 'viem'
import { SYMBOL, abis, addresses, ensureAllowance, publicClient, send, voteSalt } from './chain'
import { CaseState, Vote, parseUsdc, timeLeft, usdc, type Case } from './data'

export function JudgePanel({ ctx }: { ctx: Ctx }) {
  const { snap, me, busy, run } = ctx
  const [amount, setAmount] = useState('')
  const held = snap.cases.find((c) => c.id === snap.me.seatedCase)
  const seat = held && held.state === CaseState.SEATED ? held : undefined
  const waiting = snap.cases.filter((c) => c.state === CaseState.DRAWING && snap.now < c.drawDeadline)
  const value = parseUsdc(amount)

  const stake = () =>
    run(async () => {
      await ensureAllowance(me, 'court', value)
      await send(me, { to: 'court', fn: 'stake', args: [value] })
      setAmount('')
    }, 'Đã nạp tiền cọc.')

  return (
    <>
      <h1>Judge</h1>
      <section className="panel">
        <div className="stats">
          <div>
            <b>{String(snap.judgeCount)}</b>
            <span>ví đang đặt cọc làm Judge</span>
          </div>
          <div>
            <b>{usdc(snap.me.stake)}</b>
            <span>
              {SYMBOL} tiền cọc của bạn
              {snap.me.locked > 0n && ` (${usdc(snap.me.locked)} đang bị giữ chờ hạn kháng cáo)`}
            </span>
          </div>
          <div>
            <b>{usdc(snap.me.courtBalance)}</b>
            <span>{SYMBOL} bạn có thể rút</span>
          </div>
        </div>
        <p>
          Mỗi vụ xét yêu cầu mỗi ghế cọc {Number(snap.stakeRateBps) / 100}% ngân sách của milestone, tối thiểu{' '}
          {usdc(snap.stakeFloor)} {SYMBOL}. Cọc nhiều hơn chỉ giúp bạn đủ điều kiện cho vụ lớn hơn: mỗi ví vẫn một
          vé, mỗi ghế vẫn một phiếu.
          {snap.stakeMaturity > 0n &&
            ` Tiền cọc phải nằm yên ${timeSpan(snap.stakeMaturity)} trước khi vụ xét mở thì mới được tính; nạp thêm sẽ tính lại từ đầu.`}
        </p>
        <div className="row">
          <input
            inputMode="decimal"
            placeholder={`Số ${SYMBOL}`}
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
          />
          <button className="primary" disabled={busy || value === 0n} onClick={stake}>
            Nạp cọc
          </button>
          <button
            disabled={busy || value === 0n || value > snap.me.stake - snap.me.locked || held !== undefined}
            onClick={() =>
              run(async () => {
                await send(me, { to: 'court', fn: 'unstake', args: [value] })
                setAmount('')
              }, 'Tiền cọc đã về ví.')
            }
          >
            Rút cọc
          </button>
          {snap.me.courtBalance > 0n && (
            <button disabled={busy} onClick={() => run(() => send(me, { to: 'court', fn: 'withdraw' }), 'Đã rút về ví.')}>
              Rút {usdc(snap.me.courtBalance)} {SYMBOL} phí
            </button>
          )}
        </div>
        <p className="muted small">
          {held
            ? `Bạn đang giữ ghế ở tòa #${held.id}; tiền cọc bị khóa cho tới khi vụ đó kết thúc. `
            : ''}
          Judge nhận cùng một mức phí dù bỏ phiếu PASS hay FAIL và dù thuộc đa số hay thiểu số. Đã nhận ghế mà không
          reveal thì mất phần cọc của vụ đó.
        </p>
      </section>

      {seat && <Seat ctx={ctx} c={seat} />}

      {waiting.length > 0 && (
        <>
          <h2>Vụ xét đang nhận ghế</h2>
          {waiting.map((c) => {
            const campaign = snap.campaigns.find((x) => x.id === c.campaignId)
            return (
              <section key={String(c.id)} className="panel">
                <a href={`#c/${c.campaignId}`}>{campaign?.terms.title ?? `Campaign #${c.campaignId}`}</a>
                <CaseBox ctx={ctx} c={c} />
              </section>
            )
          })}
        </>
      )}
    </>
  )
}

const timeSpan = (seconds: bigint) =>
  seconds % 86400n === 0n ? `${seconds / 86400n} ngày` : `${Math.round(Number(seconds) / 3600)} giờ`

/** The case this Judge sits on: what to check, then commit and reveal. */
function Seat({ ctx, c }: { ctx: Ctx; c: Case }) {
  const { snap, me, busy, run } = ctx
  const campaign = snap.campaigns.find((x) => x.id === c.campaignId)
  if (!campaign) return null
  const index = Number(c.milestoneId)
  const info = campaign.terms.milestones[index]
  const submission = campaign.submissions.filter((s) => s.milestoneId === index).at(-1)
  const mySeat = c.judges.indexOf(me)
  const committed = BigInt(c.commitments[mySeat]) !== 0n
  const revealed = c.votes[mySeat] !== Vote.NONE
  const revealOpen = c.commits === c.seats || snap.now >= c.commitDeadline
  const reserve = mySeat >= c.size
  // The reasons are fixed at commit: their hash is part of the commitment. They are kept in
  // this browser so the reveal can send the very same text.
  const reasonKey = `ft-reason-${addresses.court}-${c.id}-${me}`
  const [reason, setReason] = useState(() => {
    try {
      return localStorage.getItem(reasonKey) ?? ''
    } catch {
      return ''
    }
  })
  const hashVote = (vote: number, salt: `0x${string}`, text: string) =>
    publicClient.readContract({
      address: addresses.court,
      abi: abis.court,
      functionName: 'hashVote',
      args: [c.id, me, vote, salt, keccak256(toBytes(text))],
    })

  const commit = (vote: number) =>
    run(async () => {
      const text = reason.trim()
      const salt = await voteSalt(c.id, me)
      try {
        localStorage.setItem(reasonKey, text)
      } catch {
        // Without storage the Judge must type the same text again at reveal.
      }
      await send(me, { to: 'court', fn: 'commit', args: [c.id, await hashVote(vote, salt, text)] })
    }, 'Đã commit. Phiếu và lý do của bạn được giữ kín cho tới lúc reveal.')

  // The vote is not stored anywhere: it is whichever choice reproduces the commitment.
  const reveal = () =>
    run(async () => {
      const text = reason.trim()
      const salt = await voteSalt(c.id, me)
      for (const vote of [Vote.PASS, Vote.FAIL]) {
        if ((await hashVote(vote, salt, text)) === c.commitments[mySeat]) {
          await send(me, { to: 'court', fn: 'reveal', args: [c.id, vote, salt, text] })
          return
        }
      }
      throw new Error(
        'Lý do này hoặc ví này không khớp với phiếu đã commit. Hãy dùng đúng ví và đúng nguyên văn lý do đã ghi lúc commit.',
      )
    }, 'Đã reveal.')

  return (
    <section className="panel current">
      <h2>Vụ xét của bạn</h2>
      <p>
        <a href={`#c/${campaign.id}`}>{campaign.terms.title}</a> · milestone {index + 1}
        {info && `: ${info.title}`}
        {c.kind === 'appeal' && ' · tòa kháng cáo'}
        {c.kind === 'extension' && ' · tòa mở rộng'} · phí {usdc(c.fee)} {SYMBOL} nếu tòa ra được phán quyết
      </p>
      <p>Mở từng đường dẫn trong bằng chứng và đối chiếu với từng tiêu chí. PASS khi mọi tiêu chí đều đạt.</p>
      <Criteria items={info?.criteria ?? []} />
      {submission && (
        <div className="submission">
          <h4>Bằng chứng của creator</h4>
          <EvidenceView evidence={submission.evidence} />
        </div>
      )}
      <CaseBox ctx={ctx} c={c} />
      {reserve && (
        <p className="callout amber">
          Bạn là Judge dự bị. Phiếu của bạn chỉ được tính (và được trả phí) khi một ghế chính không bỏ phiếu. Bạn không
          buộc phải commit; nhưng đã commit thì phải reveal, nếu không sẽ mất tiền cọc của vụ này.
        </p>
      )}

      {!committed && snap.now < c.commitDeadline && (
        <>
          <label>
            Lý do cho phiếu của bạn (ghi theo từng tiêu chí; giữ kín tới lúc reveal, rồi công khai)
            <textarea
              rows={3}
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              placeholder="Ví dụ: Tiêu chí 1 đạt (tag v1.0.0 có trên repo). Tiêu chí 2 không đạt: CI của tag báo đỏ."
            />
          </label>
          <div className="row">
            <button className="primary" disabled={busy || !reason.trim()} onClick={() => commit(Vote.PASS)}>
              Commit PASS
            </button>
            <button className="danger" disabled={busy || !reason.trim()} onClick={() => commit(Vote.FAIL)}>
              Commit FAIL
            </button>
            <span className="muted">Hạn commit: {timeLeft(snap.now, c.commitDeadline)}</span>
          </div>
          <p className="muted">
            Lý do được khóa cùng phiếu ngay lúc commit, nên không ai chép được lý do của người khác.
            {c.kind !== 'appeal' &&
              ' Nếu bạn bỏ phiếu PASS và tòa kháng cáo lật lại phán quyết, bạn mất tiền cọc của vụ này.'}
          </p>
        </>
      )}
      {!committed && snap.now >= c.commitDeadline && <p className="muted">Bạn đã bỏ lỡ hạn commit.</p>}
      {committed && !revealed && !revealOpen && (
        <p className="muted">Bạn đã commit. Reveal mở khi mọi Judge của tòa đã commit hoặc khi hết hạn commit.</p>
      )}
      {committed && !revealed && revealOpen && snap.now < c.revealDeadline && (
        <>
          <label>
            Lý do đã ghi lúc commit (phải đúng nguyên văn)
            <textarea rows={3} value={reason} onChange={(e) => setReason(e.target.value)} />
          </label>
          <div className="row">
            <button className="primary" disabled={busy || !reason.trim()} onClick={reveal}>
              Reveal phiếu của tôi
            </button>
            <span className="muted">Hạn reveal: {timeLeft(snap.now, c.revealDeadline)}</span>
          </div>
        </>
      )}
      {revealed && <p className="muted">Bạn đã reveal. Chờ vụ xét được chốt ở trang campaign.</p>}
    </section>
  )
}
