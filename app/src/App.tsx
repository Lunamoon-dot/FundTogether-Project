import { useEffect, useState } from 'react'
import { zeroAddress, type Address } from 'viem'
import {
  SYMBOL,
  addresses,
  advanceTime,
  chainName,
  connectWallet,
  connectedWallet,
  demoAccounts,
  explorer,
  isLocal,
  send,
  short,
  watchWallet,
} from './chain'
import { CampaignDetail } from './Campaign'
import { CreateCampaign } from './Create'
import { CampaignState, timeLeft, usdc, useSnapshot, type Campaign, type Snapshot } from './data'
import { JudgePanel } from './Judge'

export type View = { name: 'list' } | { name: 'create' } | { name: 'judge' } | { name: 'campaign'; id: bigint }

/** What every screen needs: the state, who is acting, how to act, how to navigate. */
export type Ctx = {
  snap: Snapshot
  me: Address
  busy: boolean
  run: (action: () => Promise<unknown>, done?: string) => Promise<void>
  go: (view: View) => void
}

function readView(): View {
  const hash = location.hash.slice(1)
  if (hash === 'create' || hash === 'judge') return { name: hash }
  if (hash.startsWith('c/')) return { name: 'campaign', id: BigInt(hash.slice(2)) }
  return { name: 'list' }
}

export function App() {
  const [accountIndex, setAccountIndex] = useState(() =>
    Number(new URLSearchParams(location.search).get('as') ?? localStorage.getItem('ft:account') ?? 1),
  )
  const [view, setView] = useState<View>(readView)
  const [busy, setBusy] = useState(false)
  const [notice, setNotice] = useState<{ kind: 'ok' | 'error'; text: string } | null>(null)
  const [wallet, setWallet] = useState<Address | null>(null)
  // Before a wallet is connected the page is read-only, as seen by nobody in particular.
  const me = isLocal ? demoAccounts[accountIndex].address : (wallet ?? zeroAddress)
  const { snapshot, error, refresh } = useSnapshot(me)

  useEffect(() => {
    const onHash = () => setView(readView())
    window.addEventListener('hashchange', onHash)
    return () => window.removeEventListener('hashchange', onHash)
  }, [])

  useEffect(() => {
    if (isLocal) return
    connectedWallet().then(setWallet, () => {})
    return watchWallet(setWallet)
  }, [])

  const connect = async () => {
    setNotice(null)
    try {
      setWallet(await connectWallet())
    } catch (cause) {
      setNotice({ kind: 'error', text: cause instanceof Error ? cause.message : String(cause) })
    }
  }

  const go = (next: View) => {
    location.hash = next.name === 'campaign' ? `c/${next.id}` : next.name === 'list' ? '' : next.name
  }

  const run: Ctx['run'] = async (action, done) => {
    if (!isLocal && !wallet) {
      await connect()
      return
    }
    setBusy(true)
    setNotice(null)
    try {
      await action()
      if (done) setNotice({ kind: 'ok', text: done })
    } catch (cause) {
      setNotice({ kind: 'error', text: cause instanceof Error ? cause.message : String(cause) })
    } finally {
      await refresh()
      setBusy(false)
    }
  }

  const chooseAccount = (index: number) => {
    localStorage.setItem('ft:account', String(index))
    setAccountIndex(index)
    setNotice(null)
  }

  return (
    <>
      <header className="top">
        <a className="brand" href="#">
          FundTogether
        </a>
        <nav>
          <a href="#" className={view.name === 'list' || view.name === 'campaign' ? 'on' : ''}>
            Campaign
          </a>
          <a href="#create" className={view.name === 'create' ? 'on' : ''}>
            Tạo campaign
          </a>
          <a href="#judge" className={view.name === 'judge' ? 'on' : ''}>
            Judge
          </a>
        </nav>
        <div className="account">
          {isLocal ? (
            <select value={accountIndex} onChange={(e) => chooseAccount(Number(e.target.value))}>
              {demoAccounts.map((a, i) => (
                <option key={a.address} value={i}>
                  {a.label} · {short(a.address)}
                </option>
              ))}
            </select>
          ) : wallet ? (
            <span className="wallet" title={wallet}>
              {short(wallet)}
            </span>
          ) : (
            <button className="primary" onClick={connect}>
              Kết nối ví
            </button>
          )}
          {(isLocal || wallet) && (
            <span className="balance">{snapshot ? `${usdc(snapshot.me.token)} ${SYMBOL}` : '…'}</span>
          )}
        </div>
      </header>

      {isLocal ? (
        <div className="devbar">
          <span>
            Chain local · tài khoản thử nghiệm, không có giá trị thật
            {snapshot && <> · giờ trên chain: {new Date(Number(snapshot.now) * 1000).toLocaleString('vi-VN')}</>}
          </span>
          <span className="devactions">
            Tua thời gian:
            {[
              ['1 giờ', 3600],
              ['1 ngày', 86400],
              ['7 ngày', 604800],
            ].map(([label, seconds]) => (
              <button key={label} disabled={busy} onClick={() => run(() => advanceTime(seconds as number))}>
                +{label}
              </button>
            ))}
            <button
              disabled={busy}
              onClick={() =>
                run(
                  () => send(me, { to: 'token', fn: 'mint', args: [me, 1000_000000n] }),
                  `Đã nhận 1.000 ${SYMBOL}.`,
                )
              }
            >
              Nhận 1.000 {SYMBOL}
            </button>
          </span>
        </div>
      ) : (
        <div className="devbar">
          <span>
            {chainName}
            {!wallet && ' · bạn đang xem ở chế độ chỉ đọc; kết nối ví để góp, nộp bằng chứng hoặc làm Judge'}
          </span>
          {explorer && (
            <span className="devactions">
              <a href={`${explorer}/address/${addresses.escrow}`} target="_blank" rel="noreferrer">
                Xem hợp đồng trên explorer
              </a>
            </span>
          )}
        </div>
      )}

      <main>
        {notice && (
          <div className={`notice ${notice.kind}`} role="status">
            {notice.text}
            <button className="link" onClick={() => setNotice(null)}>
              Đóng
            </button>
          </div>
        )}
        {error && <div className="notice error">{error}</div>}
        {!snapshot ? (
          !error && <p className="muted">Đang đọc chain…</p>
        ) : (
          <Screen ctx={{ snap: snapshot, me, busy, run, go }} view={view} />
        )}
      </main>
    </>
  )
}

function Screen({ ctx, view }: { ctx: Ctx; view: View }) {
  if (view.name === 'create') return <CreateCampaign ctx={ctx} />
  if (view.name === 'judge') return <JudgePanel ctx={ctx} />
  if (view.name === 'campaign') {
    const campaign = ctx.snap.campaigns.find((c) => c.id === view.id)
    return campaign ? <CampaignDetail ctx={ctx} campaign={campaign} /> : <p>Không có campaign #{String(view.id)}.</p>
  }
  return <CampaignList ctx={ctx} />
}

export function StateBadge({ campaign }: { campaign: Campaign }) {
  const map: Record<number, [string, string]> = {
    [CampaignState.FUNDING]: ['Đang gọi vốn', 'blue'],
    [CampaignState.ACTIVE]: ['Đang thực hiện', 'amber'],
    [CampaignState.COMPLETED]: ['Hoàn thành', 'green'],
    [CampaignState.REFUNDING]: ['Hoàn tiền', 'red'],
  }
  const [label, tone] = map[campaign.state]
  return <span className={`badge ${tone}`}>{label}</span>
}

function CampaignList({ ctx }: { ctx: Ctx }) {
  const { snap } = ctx
  if (snap.campaigns.length === 0) {
    return (
      <div className="empty">
        <h1>Chưa có campaign nào</h1>
        <p>Tiền tài trợ nằm trong escrow và chỉ được chi theo từng milestone, sau khi có đủ 3 phiếu PASS của các Judge.</p>
        <a className="button primary" href="#create">
          Tạo campaign đầu tiên
        </a>
      </div>
    )
  }
  return (
    <>
      <h1>Campaign</h1>
      <div className="cards">
        {[...snap.campaigns].reverse().map((c) => {
          const paid = c.milestones.filter((m) => m.state === 2).length
          return (
            <a key={String(c.id)} className="card" href={`#c/${c.id}`}>
              <div className="cardhead">
                <StateBadge campaign={c} />
                <span className="muted">{c.terms.category}</span>
              </div>
              <h2>{c.terms.title}</h2>
              <p className="clamp">{c.terms.summary}</p>
              <div className="bar">
                <i style={{ width: `${Number((c.raised * 100n) / c.goal)}%` }} />
              </div>
              <div className="cardfoot">
                <span>
                  <b>{usdc(c.raised)}</b> / {usdc(c.goal)} {SYMBOL}
                </span>
                <span className="muted">
                  {c.state === CampaignState.FUNDING
                    ? timeLeft(snap.now, c.fundingDeadline)
                    : `${paid}/${c.milestones.length} milestone đã trả`}
                </span>
              </div>
            </a>
          )
        })}
      </div>
    </>
  )
}
