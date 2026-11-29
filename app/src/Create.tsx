import { useState } from 'react'
import { decodeEventLog } from 'viem'
import type { Ctx } from './App'
import { SYMBOL, abis, addresses, send } from './chain'
import { parseUsdc, usdc } from './data'

type Row = { title: string; budget: string; days: string; criteria: string }
const CATEGORIES = ['OPEN_SOURCE', 'RESEARCH', 'CONTENT', 'DESIGN', 'OTHER']
const emptyRow = (): Row => ({ title: '', budget: '', days: '14', criteria: '' })

export function CreateCampaign({ ctx }: { ctx: Ctx }) {
  const { snap, me, busy, run, go } = ctx
  const [title, setTitle] = useState('')
  const [summary, setSummary] = useState('')
  const [category, setCategory] = useState('OPEN_SOURCE')
  const [links, setLinks] = useState('')
  const [fundingDays, setFundingDays] = useState('14')
  const [fee, setFee] = useState('1')
  const [staged, setStaged] = useState(false)
  const [courtSize, setCourtSize] = useState(3)
  const [roundDays, setRoundDays] = useState('7')
  const [rows, setRows] = useState<Row[]>([emptyRow()])
  const update = (index: number, patch: Partial<Row>) =>
    setRows(rows.map((row, i) => (i === index ? { ...row, ...patch } : row)))

  let budgets: bigint[] = []
  let feeBps = 0n
  try {
    budgets = rows.map((row) => parseUsdc(row.budget))
    feeBps = BigInt(Math.round(Number(fee.replace(',', '.')) * 100) || 0)
  } catch {
    // Left as zero; the checks below report it.
  }
  const goal = budgets.reduce((sum, value) => sum + value, 0n)
  const problems: string[] = []
  if (!title.trim()) problems.push('Cần có tên campaign.')
  rows.forEach((row, i) => {
    if (!row.title.trim()) problems.push(`Milestone ${i + 1} cần có tên.`)
    if (!row.criteria.trim()) problems.push(`Milestone ${i + 1} cần ít nhất một tiêu chí nghiệm thu.`)
    const judgeFee = ((budgets[i] ?? 0n) * feeBps) / 10000n
    if (judgeFee === 0n) problems.push(`Milestone ${i + 1}: phí cho mỗi Judge đang bằng 0.`)
    else if ((budgets[i] ?? 0n) <= BigInt(4 * courtSize + 8) * judgeFee)
      problems.push(`Tỉ lệ phí Judge quá cao: phải dưới ${courtSize === 5 ? '3,57' : '5'}% với tòa ${courtSize} Judge.`)
    if (!(Number(row.days) > 0)) problems.push(`Milestone ${i + 1} cần thời hạn nộp lớn hơn 0 ngày.`)
  })
  if (!(Number(fundingDays) > 0)) problems.push('Thời gian gọi vốn phải lớn hơn 0 ngày.')
  if (staged && !(Number(roundDays) > 0)) problems.push('Thời gian mỗi vòng góp sau phải lớn hơn 0 ngày.')

  const create = () =>
    run(async () => {
      const terms = JSON.stringify({
        version: 1,
        title: title.trim(),
        summary: summary.trim(),
        category,
        links: links.split(/\s+/).filter(Boolean),
        milestones: rows.map((row) => ({
          title: row.title.trim(),
          criteria: row.criteria.split('\n').map((line) => line.trim()).filter(Boolean),
        })),
      })
      const deadline = snap.now + BigInt(Math.round(Number(fundingDays) * 86400))
      const windows = rows.map((row) => BigInt(Math.round(Number(row.days) * 86400)))
      const receipt = await send(me, {
        to: 'escrow',
        fn: 'createCampaign',
        args: [goal, deadline, staged ? BigInt(Math.round(Number(roundDays) * 86400)) : 0n, feeBps, courtSize, budgets, windows, terms],
      })
      for (const log of receipt.logs) {
        if (log.address.toLowerCase() !== addresses.escrow.toLowerCase()) continue
        const event = decodeEventLog({ abi: abis.escrow, data: log.data, topics: log.topics }) as any
        if (event.eventName === 'CampaignCreated') go({ name: 'campaign', id: event.args.campaignId })
      }
    }, 'Đã tạo campaign. Điều khoản đã đóng băng trên chain.')

  return (
    <>
      <h1>Tạo campaign</h1>
      <p className="muted">
        Mọi thứ dưới đây đóng băng ngay khi tạo: goal, milestone, ngân sách, tiêu chí. Tiền chỉ đến tay bạn theo từng
        milestone, sau khi có đủ phiếu PASS của các Judge.
      </p>
      <section className="panel form">
        <label>
          Tên campaign
          <input value={title} onChange={(e) => setTitle(e.target.value)} placeholder="Ví dụ: Thư viện xử lý tiếng Việt, quý 1/2027" />
        </label>
        <label>
          Mô tả ngắn
          <textarea value={summary} onChange={(e) => setSummary(e.target.value)} />
        </label>
        <div className="row">
          <label>
            Loại công việc
            <select value={category} onChange={(e) => setCategory(e.target.value)}>
              {CATEGORIES.map((c) => (
                <option key={c}>{c}</option>
              ))}
            </select>
          </label>
          <label>
            Cách gọi vốn
            <select value={staged ? 'staged' : 'whole'} onChange={(e) => setStaged(e.target.value === 'staged')}>
              <option value="whole">Một lần cho cả campaign</option>
              <option value="staged">Theo từng milestone</option>
            </select>
          </label>
          <label>
            Tòa đầu của mỗi lần nộp
            <select value={courtSize} onChange={(e) => setCourtSize(Number(e.target.value))}>
              <option value={3}>3 Judge</option>
              <option value={5}>5 Judge</option>
            </select>
          </label>
          <label>
            {staged ? 'Thời gian gọi vốn cho milestone 1 (ngày)' : 'Thời gian gọi vốn (ngày)'}
            <input className="narrow" inputMode="decimal" value={fundingDays} onChange={(e) => setFundingDays(e.target.value)} />
          </label>
          {staged && (
            <label>
              Thời gian mỗi vòng góp sau (ngày)
              <input className="narrow" inputMode="decimal" value={roundDays} onChange={(e) => setRoundDays(e.target.value)} />
            </label>
          )}
          <label>
            Phí cho mỗi Judge (% ngân sách milestone)
            <input className="narrow" inputMode="decimal" value={fee} onChange={(e) => setFee(e.target.value)} />
          </label>
        </div>
        <p className="muted small">
          <>
            {staged
              ? 'Theo từng milestone: backer chỉ góp cho milestone kế tiếp, sau khi đã thấy kết quả milestone trước. Bạn chỉ chắc chắn có ngân sách của milestone đang làm; một vòng góp không đủ thì campaign dừng ở đó.'
              : 'Một lần: toàn bộ goal được góp trước khi bắt đầu. Bạn chắc chắn có đủ ngân sách cho mọi milestone được nghiệm thu; backer cam kết tiền cho cả campaign ngay từ đầu.'}
          </>
        </p>
        <p className="muted small">
          {courtSize === 5
            ? 'Tòa 5 Judge: PASS cần đủ 5 phiếu PASS, tòa kháng cáo có 7 Judge. Theo mô hình, cả hai loại phán quyết sai giảm khoảng một nửa so với tòa 3 Judge; đổi lại mỗi lần nộp tốn thêm khoảng 2,5 phí Judge và cần nhiều Judge hơn.'
            : 'Tòa 3 Judge: PASS cần đủ 3 phiếu PASS, tòa kháng cáo có 5 Judge. Ít phí hơn; phù hợp với milestone giá trị nhỏ.'}
        </p>
        <label>
          Đường dẫn (repo, website), cách nhau bằng dấu cách
          <input value={links} onChange={(e) => setLinks(e.target.value)} placeholder="https://…" />
        </label>
      </section>

      <h2>Milestone</h2>
      {rows.map((row, index) => (
        <section key={index} className="panel form">
          <div className="titlerow">
            <h3>Milestone {index + 1}</h3>
            {rows.length > 1 && (
              <button className="link" onClick={() => setRows(rows.filter((_, i) => i !== index))}>
                Xóa
              </button>
            )}
          </div>
          <div className="row">
            <label className="grow">
              Tên
              <input value={row.title} onChange={(e) => update(index, { title: e.target.value })} />
            </label>
            <label>
              Ngân sách ({SYMBOL})
              <input className="narrow" inputMode="decimal" value={row.budget} onChange={(e) => update(index, { budget: e.target.value })} />
            </label>
            <label>
              Hạn nộp (ngày)
              <input className="narrow" inputMode="decimal" value={row.days} onChange={(e) => update(index, { days: e.target.value })} />
            </label>
          </div>
          <label>
            Tiêu chí nghiệm thu, mỗi dòng một tiêu chí
            <textarea
              value={row.criteria}
              onChange={(e) => update(index, { criteria: e.target.value })}
              placeholder={'Tag v1.4 tồn tại trên repo\nCI của tag đó xanh\nCHANGELOG có mục v1.4'}
            />
          </label>
          <p className="muted small">
            Viết tiêu chí sao cho một người không chuyên sâu kiểm được bằng cách mở đường dẫn. Hạn nộp tính từ lúc
            milestone này bắt đầu.
          </p>
        </section>
      ))}
      <div className="row">
        <button disabled={rows.length >= 8} onClick={() => setRows([...rows, emptyRow()])}>
          Thêm milestone
        </button>
      </div>

      <section className="panel">
        <p>
          Goal: <b>{usdc(goal)} {SYMBOL}</b> (tổng ngân sách các milestone). Mỗi Judge có phiếu hợp lệ nhận{' '}
          {Number(feeBps) / 100}% ngân sách của milestone: {courtSize} Judge cho một lần xét, thêm 2 Judge nếu phiếu PASS
          không nhất trí. Kháng cáo không lật được phán quyết thì bên kháng cáo trả phí tòa kháng cáo.
        </p>
        {problems.length > 0 && (
          <ul className="problems">
            {problems.map((problem) => (
              <li key={problem}>{problem}</li>
            ))}
          </ul>
        )}
        <button className="primary" disabled={busy || problems.length > 0} onClick={create}>
          Tạo campaign
        </button>
      </section>
    </>
  )
}
