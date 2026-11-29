import { useState } from 'react'
import { StateBadge, type Ctx } from './App'
import { SYMBOL, ensureAllowance, labelOf, send } from './chain'
import {
  CampaignState,
  CaseState,
  claimBlocker,
  END_REASONS,
  MilestoneState,
  Outcome,
  Vote,
  canSettle,
  parseUsdc,
  timeLeft,
  usdc,
  type Campaign,
  type Case,
  type Evidence,
  type EvidenceItem,
} from './data'

const EVIDENCE_TYPES = ['GIT_COMMIT', 'GIT_TAG', 'RELEASE_ARTIFACT', 'DOCUMENT', 'MEDIA', 'DATASET', 'URL']

export function CampaignDetail({ ctx, campaign }: { ctx: Ctx; campaign: Campaign }) {
  const { snap, me, busy, run } = ctx
  const isCreator = campaign.creator === me
  const missing = campaign.fundingGap
  const staged = campaign.roundWindow > 0n
  const forfeitedDeposit =
    campaign.state === CampaignState.REFUNDING
      ? campaign.refundPool - (campaign.raised - campaign.creatorCredited - campaign.judgePaid)
      : 0n
  const fundingOpen = campaign.state === CampaignState.FUNDING && snap.now < campaign.fundingDeadline
  const [amount, setAmount] = useState('')
  const owedToCreator = campaign.creatorCredited - campaign.creatorWithdrawn
  const myRefund =
    campaign.state === CampaignState.REFUNDING && campaign.roundRaised > 0n
      ? (campaign.myRoundContribution * campaign.refundPool) / campaign.roundRaised
      : 0n

  const contribute = () =>
    run(async () => {
      const value = parseUsdc(amount)
      await ensureAllowance(me, 'escrow', value)
      await send(me, { to: 'escrow', fn: 'contribute', args: [campaign.id, value] })
      setAmount('')
    }, 'Đã góp vào escrow.')

  return (
    <>
      <a className="back" href="#">
        ← Tất cả campaign
      </a>
      <div className="titlerow">
        <h1>{campaign.terms.title}</h1>
        <StateBadge campaign={campaign} />
      </div>
      <p className="muted">
        #{String(campaign.id)} · {campaign.terms.category} · tạo bởi {labelOf(campaign.creator)}
        {isCreator && ' (bạn)'}
      </p>
      {campaign.terms.summary && <p className="summary">{campaign.terms.summary}</p>}
      {campaign.terms.links.length > 0 && (
        <p>
          {campaign.terms.links.map((link) => (
            <a key={link} className="extlink" href={link} target="_blank" rel="noreferrer">
              {link}
            </a>
          ))}
        </p>
      )}

      <section className="panel">
        <div className="bar big">
          <i style={{ width: `${Number((campaign.raised * 100n) / campaign.goal)}%` }} />
        </div>
        <div className="stats">
          <div>
            <b>{usdc(campaign.raised)}</b>
            <span>đã góp trên {usdc(campaign.goal)} {SYMBOL}</span>
          </div>
          <div>
            <b>{usdc(campaign.creatorCredited)}</b>
            <span>đã chi cho creator</span>
          </div>
          <div>
            <b>{usdc(campaign.judgePaid)}</b>
            <span>phí Judge ({Number(campaign.feeBps) / 100}% milestone mỗi Judge)</span>
          </div>
          <div>
            <b>{usdc(campaign.myContribution)}</b>
            <span>bạn đã góp</span>
          </div>
        </div>

        <p className="muted">
          {staged
            ? `Gọi vốn theo từng milestone: mỗi milestone có một vòng góp riêng, mở sau khi milestone trước đã được nghiệm thu (${Number(campaign.roundWindow) / 86400} ngày mỗi vòng).`
            : 'Gọi vốn một lần cho cả campaign; tiền được chi dần theo từng milestone.'}{' '}
          Tòa đầu của mỗi lần nộp có {campaign.courtSize} Judge; PASS cần đủ {campaign.courtSize} phiếu PASS.
        </p>
        {campaign.state === CampaignState.FUNDING && !staged && (
          <p className="muted">
            Hạn gọi vốn: {timeLeft(snap.now, campaign.fundingDeadline)}. Phải đủ goal thì campaign mới bắt đầu;
            không đủ thì mọi người nhận lại 100%.
          </p>
        )}
        {campaign.state === CampaignState.FUNDING && staged && (
          <p className="muted">
            Vòng góp cho milestone {campaign.current + 1}: đã có {usdc(campaign.roundRaised)} trên{' '}
            {usdc(campaign.milestones[campaign.current].budget)} {SYMBOL}. Hạn:{' '}
            {timeLeft(snap.now, campaign.fundingDeadline)}. Đủ thì creator bắt đầu làm milestone này; không đủ thì
            vòng này hoàn 100% và campaign dừng, các milestone đã nghiệm thu không bị ảnh hưởng.
          </p>
        )}
        {fundingOpen && (
          <div className="row">
            <input
              inputMode="decimal"
              placeholder={`Số ${SYMBOL} (còn thiếu ${usdc(missing)})`}
              value={amount}
              onChange={(e) => setAmount(e.target.value)}
            />
            <button className="primary" disabled={busy || !amount} onClick={contribute}>
              Góp
            </button>
            <button disabled={busy} onClick={() => setAmount(String(Number(missing) / 1e6))}>
              Góp đủ phần còn thiếu
            </button>
          </div>
        )}

        {campaign.state === CampaignState.REFUNDING && (
          <div className="callout red">
            <b>Campaign kết thúc và hoàn tiền.</b> Lý do: {END_REASONS[campaign.endReason]}. Quỹ hoàn:{' '}
            {usdc(campaign.refundPool)} {SYMBOL}
            {forfeitedDeposit > 0n && ` (gồm ${usdc(forfeitedDeposit)} tiền đặt cọc của creator bị mất)`}
            {staged && ' (chia cho người đã góp vào vòng của milestone đang dở; tiền các vòng trước đã trả cho milestone đã nghiệm thu)'}.
            {campaign.myRoundContribution > 0n && (
              <div className="row">
                {campaign.myRefundClaimed ? (
                  <span>Bạn đã nhận phần hoàn của mình.</span>
                ) : (
                  <button
                    className="primary"
                    disabled={busy}
                    onClick={() =>
                      run(() => send(me, { to: 'escrow', fn: 'claimRefund', args: [campaign.id] }), 'Đã nhận tiền hoàn.')
                    }
                  >
                    Nhận lại {usdc(myRefund)} {SYMBOL}
                  </button>
                )}
              </div>
            )}
          </div>
        )}
        {campaign.state === CampaignState.COMPLETED && (
          <div className="callout green">
            <b>Mọi milestone đã được nghiệm thu.</b>
          </div>
        )}

        {isCreator && owedToCreator > 0n && (
          <div className="row">
            <button
              className="primary"
              disabled={busy}
              onClick={() =>
                run(() => send(me, { to: 'escrow', fn: 'withdrawCreator', args: [campaign.id] }), 'Đã rút về ví.')
              }
            >
              Rút {usdc(owedToCreator)} {SYMBOL} đã được nghiệm thu
            </button>
          </div>
        )}

        {snap.me.bondCredit > 0n && (
          <div className="row">
            <button
              disabled={busy}
              onClick={() => run(() => send(me, { to: 'escrow', fn: 'withdrawBond' }), 'Tiền cược đã về ví.')}
            >
              Rút {usdc(snap.me.bondCredit)} {SYMBOL} được trả lại (tiền cược kháng cáo, tiền đặt cọc của creator)
            </button>
          </div>
        )}

        {canSettle(campaign, snap.cases, snap.now) && (
          <div className="callout amber">
            Đã tới lúc chốt bước tiếp theo (hết hạn, hoặc tòa đã xong). Ai cũng bấm được.
            <div className="row">
              <button
                className="primary"
                disabled={busy}
                onClick={() => run(() => send(me, { to: 'escrow', fn: 'settle', args: [campaign.id] }), 'Đã chốt.')}
              >
                Chốt
              </button>
            </div>
          </div>
        )}
      </section>

      <h2>Milestone</h2>
      {campaign.milestones.map((_, index) => (
        <MilestoneCard key={index} ctx={ctx} campaign={campaign} index={index} />
      ))}
      <p className="muted small">Số liệu đọc trực tiếp từ hợp đồng trên chain; trang tự cập nhật theo từng block.</p>
    </>
  )
}

function MilestoneCard({ ctx, campaign, index }: { ctx: Ctx; campaign: Campaign; index: number }) {
  const { snap, me } = ctx
  const milestone = campaign.milestones[index]
  const info = campaign.terms.milestones[index]
  const isCurrent = campaign.state === CampaignState.ACTIVE && campaign.current === index
  const cases = snap.cases.filter((c) => c.campaignId === campaign.id && Number(c.milestoneId) === index)
  const submissions = campaign.submissions.filter((s) => s.milestoneId === index)
  const awaiting = isCurrent && milestone.state === MilestoneState.AWAITING
  const status =
    milestone.state === MilestoneState.PAID
      ? ['Đã nghiệm thu', 'green']
      : !isCurrent
        ? [
            campaign.state === CampaignState.REFUNDING
              ? 'Đã dừng'
              : campaign.state === CampaignState.FUNDING && campaign.roundWindow > 0n && campaign.current === index
                ? 'Đang gọi vốn'
                : 'Chưa tới lượt',
            'gray',
          ]
        : milestone.state === MilestoneState.IN_REVIEW
          ? [['Tòa đang xét', 'Phiếu PASS lệch — đang lấy thêm 2 Judge', 'Tòa kháng cáo đang xét'][milestone.stage], 'amber']
          : milestone.state === MilestoneState.APPEALABLE
            ? ['Tòa phán PASS — trong hạn kháng cáo', 'amber']
          : [milestone.submissions === 0 ? 'Chờ nộp bằng chứng' : 'Bị FAIL — chờ nộp lại', 'blue']

  return (
    <section className={`panel milestone ${isCurrent ? 'current' : ''}`}>
      <div className="titlerow">
        <h3>
          {index + 1}. {info?.title ?? 'Milestone'}
        </h3>
        <span className={`badge ${status[1]}`}>{status[0]}</span>
      </div>
      <p className="muted">
        Ngân sách {usdc(milestone.budget)} {SYMBOL}
        {milestone.fees > 0n && <> · phí Judge đã phát sinh {usdc(milestone.fees)}</>}
        {milestone.deposit > 0n && <> · creator đang đặt cọc {usdc(milestone.deposit)}</>}
        {awaiting && <> · hạn nộp: {timeLeft(snap.now, milestone.deadline)}</>}
      </p>
      <Criteria items={info?.criteria ?? []} />

      {submissions.map((submission) => (
        <div key={submission.submission} className="submission">
          <h4>{submission.submission === 1 ? 'Bằng chứng' : 'Bằng chứng nộp lại'}</h4>
          <EvidenceView evidence={submission.evidence} />
        </div>
      ))}
      {cases.map((c) => (
        <CaseBox key={String(c.id)} ctx={ctx} c={c} />
      ))}
      {isCurrent && milestone.state === MilestoneState.APPEALABLE && (
        <AppealBox ctx={ctx} campaign={campaign} index={index} />
      )}
      {awaiting && campaign.creator === me && snap.now < milestone.deadline && (
        <EvidenceForm ctx={ctx} campaign={campaign} />
      )}
    </section>
  )
}

/** A PASS that can still be appealed: what an appeal costs, and what each result means. */
function AppealBox({ ctx, campaign, index }: { ctx: Ctx; campaign: Campaign; index: number }) {
  const { snap, me, busy, run } = ctx
  const milestone = campaign.milestones[index]
  const appealSeats = campaign.courtSize + 2
  const bond = BigInt(appealSeats + 3) * milestone.fee
  const missing = bond - milestone.appealRaised
  const open = snap.now < milestone.deadline
  const [share, setShare] = useState('')
  const shareValue = (() => {
    try {
      return parseUsdc(share)
    } catch {
      return 0n
    }
  })()
  const shareOk = shareValue >= milestone.fee && shareValue < missing
  const appeal = () =>
    run(async () => {
      await ensureAllowance(me, 'escrow', missing)
      await send(me, { to: 'escrow', fn: 'appeal', args: [campaign.id] })
    }, `Đã kháng cáo. ${appealSeats} Judge chưa từng xét vụ này sẽ xét lại đúng bằng chứng này.`)
  const fund = () =>
    run(async () => {
      await ensureAllowance(me, 'escrow', shareValue)
      await send(me, { to: 'escrow', fn: 'fundAppeal', args: [campaign.id, shareValue] })
      setShare('')
    }, 'Đã góp vào tiền cược kháng cáo. Kháng cáo mở khi đủ tiền cược.')

  return (
    <div className="callout amber">
      <b>Tòa phán PASS.</b>{' '}
      {open ? `Hạn kháng cáo: ${timeLeft(snap.now, milestone.deadline)}. ` : 'Đã hết hạn kháng cáo. '}
      Ai cũng được kháng cáo, một lần cho mỗi lần nộp. Kháng cáo cần tiền cược {usdc(bond)} {SYMBOL}; nhiều người
      có thể cùng góp, mỗi phần ít nhất {usdc(milestone.fee)} {SYMBOL}, và chia kết quả theo tỉ lệ đã góp.{' '}
      {appealSeats} Judge mới xét lại; cần {(appealSeats + 1) / 2} phiếu FAIL để lật phán quyết.
      {milestone.appealRaised > 0n && (
        <>
          {' '}
          <b>
            Đã có {usdc(milestone.appealRaised)} trên {usdc(bond)} {SYMBOL} tiền cược.
          </b>{' '}
          Hết hạn mà chưa đủ thì mọi phần góp được trả lại.
        </>
      )}
      <ul>
        <li>
          Lật được: nhận lại đủ tiền cược, cộng một nửa số tiền cọc bị phạt của các Judge đã bỏ phiếu PASS.
        </li>
        <li>
          Không lật được: tiền cược trả phí cho tòa kháng cáo và bồi thường {usdc(3n * milestone.fee)} {SYMBOL} cho
          creator vì bị chậm; phần còn lại trả về.
        </li>
      </ul>
      {open && (
        <div className="row">
          <button disabled={busy} onClick={appeal}>
            {milestone.appealRaised > 0n ? 'Góp nốt và mở kháng cáo' : 'Kháng cáo'} (cược {usdc(missing)} {SYMBOL})
          </button>
          <input
            inputMode="decimal"
            placeholder={`Hoặc góp một phần (từ ${usdc(milestone.fee)} ${SYMBOL})`}
            value={share}
            onChange={(e) => setShare(e.target.value)}
          />
          <button disabled={busy || !shareOk} onClick={fund}>
            Góp một phần
          </button>
        </div>
      )}
    </div>
  )
}

export function Criteria({ items }: { items: string[] }) {
  if (items.length === 0) return null
  return (
    <div className="criteria">
      <h4>Tiêu chí nghiệm thu</h4>
      <ul>
        {items.map((item, i) => (
          <li key={i}>{item}</li>
        ))}
      </ul>
    </div>
  )
}

export function EvidenceView({ evidence }: { evidence: Evidence }) {
  return (
    <div className="evidence">
      {evidence.note && <p>{evidence.note}</p>}
      <ul>
        {evidence.items.map((item, i) => (
          <li key={i}>
            <span className="tag">{item.type}</span>{' '}
            <a href={item.url} target="_blank" rel="noreferrer">
              {item.url}
            </a>
            {item.ref && <code> {item.ref}</code>}
          </li>
        ))}
      </ul>
    </div>
  )
}

const OUTCOMES = ['', 'PASS', 'FAIL', 'Vô hiệu']

/** One court: who sits, what they have done, and what happens next. */
export function CaseBox({ ctx, c }: { ctx: Ctx; c: Case }) {
  const { snap, me, busy, run } = ctx
  const campaign = snap.campaigns.find((x) => x.id === c.campaignId)
  const claiming = c.state === CaseState.DRAWING && snap.now < c.drawDeadline
  const seedFixed = BigInt(c.seed) !== 0n
  let headline: string
  if (c.state === CaseState.DRAWING) {
    headline = claiming
      ? `Đang nhận ghế (${Math.min(c.seats, c.size)}/${c.size}${c.seats > c.size ? `, ${c.seats - c.size} dự bị` : ''}) · ${timeLeft(snap.now, c.drawDeadline)}`
      : `Không đủ ${c.size} Judge nhận ghế`
  } else if (c.state === CaseState.SEATED) {
    const revealOpen = c.commits === c.seats || snap.now >= c.commitDeadline
    headline = !revealOpen
      ? `Đang commit (${c.commits} phiếu) · ${timeLeft(snap.now, c.commitDeadline)}`
      : `Đang reveal (${c.reveals}/${c.commits}) · ${timeLeft(snap.now, c.revealDeadline)}`
  } else {
    headline = `Kết quả: ${OUTCOMES[c.outcome]}`
  }
  const tone = c.state !== CaseState.CLOSED ? 'amber' : c.outcome === Outcome.PASS ? 'green' : c.outcome === Outcome.FAIL ? 'red' : 'gray'
  const blocker = claiming ? claimBlocker(snap, c, campaign) : null

  return (
    <div className="case">
      <div className="titlerow">
        <h4>
          {{ first: 'Tòa', extension: 'Tòa mở rộng (thêm 2 Judge)', appeal: `Tòa kháng cáo (${c.size} Judge)` }[c.kind]} #{String(c.id)}
          {c.excludedCaseId > 0n && (
            <span className="muted">
              {' '}
              ·{' '}
              {snap.cases.find((x) => x.id === c.excludedCaseId)?.outcome === Outcome.VOID
                ? 'lập lại sau'
                : c.kind === 'extension'
                  ? 'bổ sung phiếu cho'
                  : 'xét lại phán quyết của'}{' '}
              tòa #
              {String(c.excludedCaseId)}
            </span>
          )}
          <span className="muted"> · cọc mỗi ghế {usdc(c.requiredStake)} {SYMBOL}</span>
        </h4>
        <span className={`badge ${tone}`}>{headline}</span>
      </div>
      {c.held && (
        <p className="muted">
          Tiền cọc của các Judge đã bỏ phiếu PASS đang bị giữ cho tới khi hết hạn kháng cáo hoặc tòa kháng cáo phán
          xong.
        </p>
      )}
      {c.seats > 0 && (
        <ul className="seats">
          {c.judges.slice(0, c.seats).map((judge, seat) => {
            const vote = c.votes[seat]
            const committed = BigInt(c.commitments[seat]) !== 0n
            const full = c.seats >= c.size
            const reserve = seat >= c.size
            const uncounted = c.state === CaseState.CLOSED && vote !== Vote.NONE && (c.counted & (1 << seat)) === 0
            const text =
              vote !== Vote.NONE
                ? `đã reveal: ${vote === Vote.PASS ? 'PASS' : 'FAIL'}${uncounted ? ' (không tính: tòa đã đủ phiếu)' : reserve && c.state === CaseState.CLOSED ? ' (tính thay cho ghế vắng)' : ''}`
                : c.state === CaseState.CLOSED
                  ? !full
                    ? 'đã nhận ghế, tòa không thành'
                    : reserve && !committed
                      ? 'không bỏ phiếu'
                      : 'vắng mặt — mất tiền cọc của vụ này'
                  : c.state === CaseState.DRAWING
                    ? 'đang giữ ghế'
                    : committed
                      ? 'đã commit'
                      : 'chưa commit'
            return (
              <li key={judge}>
                <b>{labelOf(judge)}</b>
                {seat >= c.size && <span className="muted"> · dự bị</span>}
                {judge === me && ' (bạn)'} — {text}
                {c.reasons[seat] && <div className="reason">“{c.reasons[seat]}”</div>}
              </li>
            )
          })}
        </ul>
      )}
      {claiming && !seedFixed && (
        <div className="row">
          <button
            disabled={busy}
            onClick={() => run(() => send(me, { to: 'court', fn: 'fixSeed', args: [c.id] }), 'Đã chốt số ngẫu nhiên của vụ xét.')}
          >
            Chốt số ngẫu nhiên
          </button>
          <span className="muted">
            Ai cũng bấm được, và nên bấm sớm: số ngẫu nhiên lấy từ block đã mở vụ xét, chain chỉ nhớ nó một thời gian.
          </span>
        </div>
      )}
      {claiming && seedFixed && (
        <div className="row">
          <button
            className="primary"
            disabled={busy || blocker !== null}
            onClick={() => run(() => send(me, { to: 'court', fn: 'claimSeat', args: [c.id] }), 'Bạn đang giữ một ghế. Ghế có thể bị vé tốt hơn thay thế cho tới hết hạn.')}
          >
            Nhận ghế
          </button>
          <span className="muted">
            {blocker ??
              `${c.size} vé thấp nhất nhận ghế trước hạn sẽ lập tòa. Vé của mỗi ví là cố định; nhận sớm hay muộn không đổi kết quả.`}
          </span>
        </div>
      )}
    </div>
  )
}

function EvidenceForm({ ctx, campaign }: { ctx: Ctx; campaign: Campaign }) {
  const { snap, me, busy, run } = ctx
  const milestone = campaign.milestones[campaign.current]
  const deposit = milestone.submissions === 0 ? (milestone.budget * snap.depositBps) / 10000n : 0n
  const [note, setNote] = useState('')
  const [items, setItems] = useState<EvidenceItem[]>([{ type: 'URL', url: '', ref: '' }])
  const update = (index: number, patch: Partial<EvidenceItem>) =>
    setItems(items.map((item, i) => (i === index ? { ...item, ...patch } : item)))
  const filled = items.filter((item) => item.url.trim())

  const submit = () =>
    run(async () => {
      const evidence = JSON.stringify({ version: 1, note: note.trim(), items: filled })
      if (deposit > 0n) await ensureAllowance(me, 'escrow', deposit)
      await send(me, { to: 'escrow', fn: 'submitEvidence', args: [campaign.id, evidence] })
    }, 'Đã nộp bằng chứng. Vụ xét đã mở, chờ bốc tòa.')

  return (
    <div className="form">
      <h4>Nộp bằng chứng</h4>
      <p className="muted small">
        Bằng chứng là công khai và không sửa được sau khi nộp. Hãy đưa đường dẫn mà Judge mở được để đối chiếu với
        từng tiêu chí.
      </p>
      {deposit > 0n && (
        <p className="callout amber">
          Nộp bằng chứng lần đầu cho milestone này kèm tiền đặt cọc {usdc(deposit)} {SYMBOL} (
          {Number(snap.depositBps) / 100}% ngân sách). Bạn nhận lại đủ khi milestone được nghiệm thu. Nếu milestone
          kết thúc với phán quyết FAIL, tiền đặt cọc được chia cho người đã góp. Lần nộp lại không cần đặt thêm.
        </p>
      )}
      <textarea placeholder="Ghi chú cho Judge" value={note} onChange={(e) => setNote(e.target.value)} />
      {items.map((item, index) => (
        <div key={index} className="row">
          <select value={item.type} onChange={(e) => update(index, { type: e.target.value })}>
            {EVIDENCE_TYPES.map((type) => (
              <option key={type}>{type}</option>
            ))}
          </select>
          <input placeholder="https://…" value={item.url} onChange={(e) => update(index, { url: e.target.value })} />
          <input
            className="narrow"
            placeholder="commit / tag"
            value={item.ref}
            onChange={(e) => update(index, { ref: e.target.value })}
          />
        </div>
      ))}
      <div className="row">
        <button onClick={() => setItems([...items, { type: 'URL', url: '', ref: '' }])}>Thêm mục</button>
        <button className="primary" disabled={busy || filled.length === 0} onClick={submit}>
          Nộp bằng chứng
        </button>
      </div>
    </div>
  )
}
