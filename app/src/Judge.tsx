import type { Ctx } from './App'
import { CaseBox, Criteria, EvidenceView } from './Campaign'
import { SYMBOL, abis, addresses, ensureAllowance, labelOf, publicClient, send, voteSalt } from './chain'
import { CaseState, Vote, timeLeft, usdc, type Case } from './data'

export function JudgePanel({ ctx }: { ctx: Ctx }) {
  const { snap, me, busy, run } = ctx
  const seat = snap.cases.find((c) => c.id === snap.me.seatedCase)
  const waiting = snap.cases.filter((c) => c.state === CaseState.DRAWING && snap.now < c.drawDeadline)

  const join = () =>
    run(async () => {
      await ensureAllowance(me, 'court', snap.judgeBond)
      await send(me, { to: 'court', fn: 'join' })
    }, 'Đã vào pool Judge.')

  return (
    <>
      <h1>Judge</h1>
      <section className="panel">
        <div className="stats">
          <div>
            <b>{snap.pool.length}</b>
            <span>Judge đang chờ trong pool</span>
          </div>
          <div>
            <b>{usdc(snap.judgeBond)}</b>
            <span>{SYMBOL} tiền cọc mỗi Judge</span>
          </div>
          <div>
            <b>{usdc(snap.me.courtBalance)}</b>
            <span>{SYMBOL} bạn có thể rút</span>
          </div>
        </div>
        <p>
          {seat
            ? `Bạn đang ngồi tòa #${seat.id}.`
            : snap.me.inPool
              ? 'Bạn đang ở trong pool và có thể được chọn bất cứ lúc nào.'
              : 'Bạn chưa ở trong pool.'}
        </p>
        <div className="row">
          {!snap.me.inPool && !seat && (
            <button className="primary" disabled={busy} onClick={join}>
              Vào pool (cọc {usdc(snap.judgeBond)} {SYMBOL})
            </button>
          )}
          {snap.me.inPool && (
            <button disabled={busy} onClick={() => run(() => send(me, { to: 'court', fn: 'leave' }), 'Đã rời pool, tiền cọc đã về ví.')}>
              Rời pool và lấy lại tiền cọc
            </button>
          )}
          {snap.me.courtBalance > 0n && (
            <button disabled={busy} onClick={() => run(() => send(me, { to: 'court', fn: 'withdraw' }), 'Đã rút về ví.')}>
              Rút {usdc(snap.me.courtBalance)} {SYMBOL}
            </button>
          )}
        </div>
        <p className="muted small">
          Trong pool: {snap.pool.length ? snap.pool.map(labelOf).join(', ') : 'chưa có ai'}. Judge nhận cùng một mức phí
          dù bỏ phiếu PASS hay FAIL và dù thuộc đa số hay thiểu số. Không reveal thì mất toàn bộ tiền cọc.
        </p>
      </section>

      {seat && <Seat ctx={ctx} c={seat} />}

      {waiting.length > 0 && (
        <>
          <h2>Vụ xét đang chờ bốc tòa</h2>
          {waiting.map((c) => (
            <section key={String(c.id)} className="panel">
              <a href={`#c/${c.campaignId}`}>Campaign #{String(c.campaignId)}</a>
              <CaseBox ctx={ctx} c={c} />
            </section>
          ))}
        </>
      )}
    </>
  )
}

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
  const revealOpen = c.commits === 3 || snap.now >= c.commitDeadline
  const hashVote = (vote: number, salt: `0x${string}`) =>
    publicClient.readContract({
      address: addresses.court,
      abi: abis.court,
      functionName: 'hashVote',
      args: [c.id, me, vote, salt],
    })

  const commit = (vote: number) =>
    run(async () => {
      const salt = await voteSalt(c.id, me)
      await send(me, { to: 'court', fn: 'commit', args: [c.id, await hashVote(vote, salt)] })
    }, 'Đã commit. Phiếu của bạn được giữ kín cho tới lúc reveal.')

  // The vote is not stored anywhere: it is whichever choice reproduces the commitment.
  const reveal = () =>
    run(async () => {
      const salt = await voteSalt(c.id, me)
      for (const vote of [Vote.PASS, Vote.FAIL]) {
        if ((await hashVote(vote, salt)) === c.commitments[mySeat]) {
          await send(me, { to: 'court', fn: 'reveal', args: [c.id, vote, salt] })
          return
        }
      }
      throw new Error('Chữ ký của ví này không tái tạo được phiếu đã commit. Hãy dùng đúng ví đã commit.')
    }, 'Đã reveal.')

  return (
    <section className="panel current">
      <h2>Vụ xét của bạn</h2>
      <p>
        <a href={`#c/${campaign.id}`}>{campaign.terms.title}</a> · milestone {index + 1}
        {info && `: ${info.title}`} · phí {usdc(c.fee)} {SYMBOL} nếu tòa ra được phán quyết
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

      {!committed && snap.now < c.commitDeadline && (
        <div className="row">
          <button className="primary" disabled={busy} onClick={() => commit(Vote.PASS)}>
            Commit PASS
          </button>
          <button className="danger" disabled={busy} onClick={() => commit(Vote.FAIL)}>
            Commit FAIL
          </button>
          <span className="muted">Hạn commit: {timeLeft(snap.now, c.commitDeadline)}</span>
        </div>
      )}
      {!committed && snap.now >= c.commitDeadline && <p className="muted">Bạn đã bỏ lỡ hạn commit.</p>}
      {committed && !revealed && !revealOpen && (
        <p className="muted">Bạn đã commit. Reveal mở khi cả ba Judge đã commit hoặc khi hết hạn commit.</p>
      )}
      {committed && !revealed && revealOpen && snap.now < c.revealDeadline && (
        <div className="row">
          <button className="primary" disabled={busy} onClick={reveal}>
            Reveal phiếu của tôi
          </button>
          <span className="muted">Hạn reveal: {timeLeft(snap.now, c.revealDeadline)}</span>
        </div>
      )}
      {revealed && <p className="muted">Bạn đã reveal. Chờ vụ xét được chốt ở trang campaign.</p>}
    </section>
  )
}
