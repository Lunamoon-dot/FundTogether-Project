// Fills a fresh local chain with campaigns in every state, by running the real protocol.
// It doubles as an end-to-end check: any rule the contracts reject makes it stop.
//   npm run chain          (in one terminal, at the repo root)
//   node app/scripts/seed.mjs
import { readFileSync } from 'node:fs'
import { createPublicClient, createWalletClient, http, keccak256, maxUint256, toHex } from 'viem'
import { mnemonicToAccount } from 'viem/accounts'
import { foundry } from 'viem/chains'

const generated = new URL('../src/generated/', import.meta.url)
const deployment = JSON.parse(readFileSync(new URL('deployment.json', generated), 'utf8'))
const abis = JSON.parse(readFileSync(new URL('abi.json', generated), 'utf8'))
const contracts = {
  escrow: { address: deployment.escrow, abi: abis.CampaignEscrow },
  court: { address: deployment.court, abi: abis.JudgeCourt },
  token: { address: deployment.token, abi: abis.MockUSDC },
}
const transport = http(deployment.rpcUrl)
const client = createPublicClient({ chain: foundry, transport })
const accounts = Array.from({ length: 20 }, (_, addressIndex) =>
  mnemonicToAccount('test test test test test test test test test test test junk', { addressIndex }),
)
const [, CREATOR, BACKER_A, BACKER_B, BACKER_C] = [0, 1, 2, 3, 4]
const USDC = 1_000_000n
const DAY = 86400
const PASS = 1
const FAIL = 2

const read = (to, functionName, args = []) => client.readContract({ ...contracts[to], functionName, args })

async function tx(from, to, functionName, args = []) {
  const account = typeof from === 'number' ? accounts[from] : accounts.find((a) => a.address === from)
  const wallet = createWalletClient({ account, chain: foundry, transport })
  const { request } = await client.simulateContract({ account, ...contracts[to], functionName, args })
  const receipt = await client.waitForTransactionReceipt({ hash: await wallet.writeContract(request) })
  if (receipt.status !== 'success') throw new Error(`${functionName} reverted`)
  // A local chain only mines when asked. A case's seed is the hash of the block that opened
  // it, readable from the next block on, so keep the chain one block ahead like a live one.
  await client.request({ method: 'evm_mine', params: [] })
}

async function warp(seconds) {
  await client.request({ method: 'evm_increaseTime', params: [seconds] })
  await client.request({ method: 'evm_mine', params: [] })
}

async function create(from, title, summary, category, links, milestones, feeBps = 100n, roundWindow = 0n, courtSize = 3) {
  const now = (await client.getBlock()).timestamp
  const terms = JSON.stringify({
    version: 1,
    title,
    summary,
    category,
    links,
    milestones: milestones.map(({ title, criteria }) => ({ title, criteria })),
  })
  const budgets = milestones.map((m) => m.budget * USDC)
  await tx(from, 'escrow', 'createCampaign', [
    budgets.reduce((a, b) => a + b, 0n),
    now + BigInt(14 * DAY),
    roundWindow,
    feeBps,
    courtSize,
    budgets,
    milestones.map(() => BigInt(14 * DAY)),
    terms,
  ])
  return read('escrow', 'campaignCount')
}

async function contribute(from, id, amount) {
  await tx(from, 'token', 'approve', [deployment.escrow, maxUint256])
  await tx(from, 'escrow', 'contribute', [id, amount * USDC])
}

async function submit(id, note, items) {
  const creator = (await read('escrow', 'getCampaign', [id])).creator
  // The first evidence of a milestone carries the creator's deposit (10% of its budget).
  await tx(creator, 'token', 'approve', [deployment.escrow, maxUint256])
  await tx(creator, 'escrow', 'submitEvidence', [id, JSON.stringify({ version: 1, note, items })])
  return currentCase(id)
}

async function currentCase(id) {
  const campaign = await read('escrow', 'getCampaign', [id])
  return (await read('escrow', 'getMilestones', [id]))[campaign.current].caseId
}

/** Every Judge claims a seat; the lowest tickets keep theirs. Returns once the claim period
 *  is over and the court is seated. */
async function draw(caseId) {
  for (let judge = 5; judge < accounts.length; judge++) {
    try {
      await tx(judge, 'court', 'claimSeat', [caseId])
    } catch {
      // a worse ticket than those already seated, or a Judge of an earlier court on this evidence
    }
  }
  const { drawDeadline } = await read('court', 'getCase', [caseId])
  const now = (await client.getBlock()).timestamp
  if (drawDeadline > now) await warp(Number(drawDeadline - now))
  const seated = await read('court', 'getCase', [caseId])
  if (seated.seats < seated.size) throw new Error(`could not seat a court for case ${caseId}`)
  return seated.judges.slice(0, seated.seats)
}

const REASONS = { [PASS]: 'Đã mở từng đường dẫn; mọi tiêu chí đều đạt.', [FAIL]: 'Có tiêu chí chưa đạt theo bằng chứng đã nộp.' }

/** Seats the campaign's current court (three Judges, two for an extension, five for an
 *  appeal), has each commit and reveal the given vote with its reasons, then settles. */
async function rule(id, caseId, votes) {
  // `votes` follows ticket order: the court's seats, then its reserves. null = stays silent.
  const judges = (await draw(caseId)).slice(0, votes.length)
  if (judges.length !== votes.length) throw new Error(`case ${caseId} seats ${judges.length} Judges`)
  const salts = judges.map((judge) => keccak256(toHex(`${caseId}:${judge}`)))
  for (let i = 0; i < judges.length; i++) {
    if (votes[i] === null) continue
    const reasonHash = keccak256(toHex(REASONS[votes[i]]))
    const commitment = await read('court', 'hashVote', [caseId, judges[i], votes[i], salts[i], reasonHash])
    await tx(judges[i], 'court', 'commit', [caseId, commitment])
  }
  // Reserves that stay silent keep reveals closed until the commit deadline.
  const { commitDeadline } = await read('court', 'getCase', [caseId])
  const now = (await client.getBlock()).timestamp
  if (commitDeadline > now) await warp(Number(commitDeadline - now))
  for (let i = 0; i < judges.length; i++) {
    if (votes[i] === null) continue
    await tx(judges[i], 'court', 'reveal', [caseId, votes[i], salts[i], REASONS[votes[i]]])
  }
  await tx(0, 'escrow', 'settle', [id])
}

/** Lets the appeal period run out unused and applies the ruling. */
async function finalize(id) {
  const campaign = await read('escrow', 'getCampaign', [id])
  const milestone = (await read('escrow', 'getMilestones', [id]))[campaign.current]
  const now = (await client.getBlock()).timestamp
  if (milestone.deadline > now) await warp(Number(milestone.deadline - now))
  await tx(0, 'escrow', 'settle', [id])
}

/** Appeals the PASS on the current milestone and returns the appeal court's case. `partner`
 *  first pays `share` of the bond; `from` pays the rest, which opens the appeal. */
async function appeal(from, id, partner, share) {
  await tx(partner, 'token', 'approve', [deployment.escrow, maxUint256])
  await tx(partner, 'escrow', 'fundAppeal', [id, share * USDC])
  await tx(from, 'token', 'approve', [deployment.escrow, maxUint256])
  await tx(from, 'escrow', 'appeal', [id])
  return currentCase(id)
}

const deployed = await client.getCode({ address: deployment.escrow }).catch(() => null)
if (!deployed || deployed === '0x') {
  console.error(
    'Chưa thấy hợp đồng trên chain tại ' + deployment.rpcUrl + '.\n' +
      'Hãy chạy `npm run dev` ở terminal khác và đợi tới dòng "[3/3] Khởi động giao diện web…" rồi chạy lại lệnh này.',
  )
  process.exit(1)
}
if ((await read('escrow', 'campaignCount')) > 0n) {
  console.error('Chain này đã có campaign. Dữ liệu mẫu chỉ nạp vào chain mới: dừng `npm run dev` rồi chạy lại nó.')
  process.exit(1)
}

const expect = (condition, message) => {
  if (!condition) throw new Error(`Seed check failed: ${message}`)
}

// --- B: fails, is corrected, passes on a split vote, and is overturned on appeal ---------
const icons = await create(CREATOR, 'Bộ icon mã nguồn mở cho ứng dụng giáo dục', 'Một bộ 120 icon SVG, giấy phép MIT.', 'DESIGN',
  ['https://example.org/icons'],
  [{ title: 'Phát hành 120 icon', budget: 300n, criteria: ['Repo công khai có đúng 120 tệp SVG', 'Tệp LICENSE là MIT', 'Có trang xem trước mọi icon'] }])
await contribute(BACKER_C, icons, 300n)
// A FAIL is final at once: the creator's second chance is the correction.
await rule(icons, await submit(icons, 'Bản phát hành đầu.', [{ type: 'URL', url: 'https://example.org/icons/v1' }]), [FAIL, FAIL, PASS])
// The corrected submission gets a split PASS, so two more Judges are drawn; one of them
// gives the third PASS vote.
await rule(icons, await submit(icons, 'Đã bổ sung trang xem trước.', [{ type: 'URL', url: 'https://example.org/icons/v1.1' }]), [PASS, PASS, FAIL])
await rule(icons, await currentCase(icons), [PASS, FAIL])
// Two people carry the appeal, half the bond of 24 each. Five new Judges overturn the PASS
// four to one: the three Judges who had voted PASS lose their stake (3 x 20), half of it to
// the two appellants. The creator's deposit of 30 goes to the backers.
await rule(icons, await appeal(BACKER_C, icons, BACKER_A, 12n), [FAIL, FAIL, FAIL, FAIL, PASS])
let campaign = await read('escrow', 'getCampaign', [icons])
expect(campaign.state === 4 && campaign.refundPool === 321n * USDC, 'the refund is 300 minus fees, plus what the slashed stake gave back and the forfeited deposit')
for (const who of [BACKER_A, BACKER_C]) {
  expect((await read('escrow', 'bondCredit', [accounts[who].address])) === 27n * USDC, 'a successful appeal returns each share of the bond with its share of the reward')
}

// --- C: still raising money -------------------------------------------------------------
const docs = await create(BACKER_B, 'Bản dịch tiếng Việt tài liệu Solidity', 'Dịch và duy trì bản tiếng Việt của tài liệu chính thức.', 'CONTENT',
  ['https://example.org/solidity-vi'],
  [
    { title: 'Dịch phần ngôn ngữ', budget: 400n, criteria: ['Mọi trang trong mục Language Description có bản dịch', 'Trang dựng được, không còn liên kết hỏng'] },
    { title: 'Dịch phần nội tại và bảo mật', budget: 350n, criteria: ['Mọi trang trong mục Internals và Security có bản dịch'] },
  ])
await contribute(BACKER_A, docs, 300n)

// --- D: funded by milestone; the first is paid, the round for the second is open ---------
const course = await create(BACKER_B, 'Khóa học Solidity miễn phí bằng tiếng Việt', 'Loạt video và bài tập, phát hành từng phần.', 'CONTENT',
  ['https://example.org/khoa-hoc'],
  [
    { title: 'Phần 1: ngôn ngữ cơ bản', budget: 200n, criteria: ['Có 6 video công khai', 'Mỗi video có bài tập kèm lời giải trong repo'] },
    { title: 'Phần 2: bảo mật hợp đồng', budget: 250n, criteria: ['Có 6 video công khai', 'Repo có ví dụ cho từng lỗi được giảng'] },
  ], 100n, BigInt(30 * DAY), 5) // 30 days: long enough to stay open through the rest of this script. First court of five.
await contribute(BACKER_A, course, 200n)
await rule(course, await submit(course, 'Phần 1 đã phát hành.', [{ type: 'URL', url: 'https://example.org/khoa-hoc/phan-1' }]), [PASS, PASS, null, PASS, PASS, PASS]) // seat 3 absent: the first reserve's vote completes the five PASS votes
await finalize(course)
campaign = await read('escrow', 'getCampaign', [course])
expect(campaign.state === 1 && campaign.current === 1 && campaign.creatorCredited === 190n * USDC, 'a paid milestone opens the round for the next one')
await contribute(BACKER_C, course, 100n)
expect((await read('escrow', 'fundingGap', [course])) === 150n * USDC, 'the open round needs the rest of its milestone')

// --- A: first milestone paid, second one waiting for the Judges ---------------------------
const lib = await create(CREATOR, 'Thư viện tách từ tiếng Việt, quý 1/2027', 'Thư viện mã nguồn mở tách từ tiếng Việt, kèm bộ kiểm thử và tài liệu.', 'OPEN_SOURCE',
  ['https://example.org/vitok'],
  [
    { title: 'Phát hành v1.0', budget: 600n, criteria: ['Tag v1.0.0 tồn tại trên repo', 'CI của tag đó xanh', 'README có hướng dẫn cài đặt và ví dụ'] },
    { title: 'Bộ đo chất lượng', budget: 400n, criteria: ['Thư mục benchmark có script chạy được', 'Báo cáo kết quả trên ít nhất hai bộ dữ liệu công khai'] },
  ])
await contribute(BACKER_A, lib, 700n)
await contribute(BACKER_B, lib, 300n)
await rule(lib, await submit(lib, 'v1.0.0 đã phát hành.', [
  { type: 'GIT_TAG', url: 'https://example.org/vitok', ref: 'v1.0.0' },
  { type: 'URL', url: 'https://example.org/vitok/actions/runs/1' },
]), [PASS, PASS, PASS])
await finalize(lib)
await tx(CREATOR, 'escrow', 'withdrawCreator', [lib])
campaign = await read('escrow', 'getCampaign', [lib])
expect(campaign.creatorWithdrawn === 582n * USDC && campaign.current === 1, 'milestone 1 pays 600 minus three fees')
await warp(2 * DAY)
const openCase = await submit(lib, 'Bộ đo và báo cáo đã có trong repo.', [
  { type: 'GIT_COMMIT', url: 'https://example.org/vitok', ref: '4f2a9c1' },
  { type: 'DOCUMENT', url: 'https://example.org/vitok/benchmark/REPORT.md' },
])
const seated = await draw(openCase)

const escrowBalance = await read('token', 'balanceOf', [deployment.escrow])
// Refund pool of #1, appeal credits, #2, #3 (unwithdrawn payout and open round), #4, then the
// creator deposits: two returned and not yet withdrawn (20, 60), one held (40).
expect(escrowBalance === (321n + 54n + 300n + 190n + 100n + 400n + 20n + 60n + 40n) * USDC, 'escrow holds exactly what it still owes')
console.log(`Đã nạp 4 campaign: #${icons} hoàn tiền, #${docs} đang gọi vốn, #${course} gọi vốn theo milestone (đang mở vòng 2), #${lib} đang chờ tòa #${openCase}.`)
console.log('Judge của tòa đang mở (3 ghế chính, rồi dự bị):', seated.map((j) => `Judge ${accounts.findIndex((a) => a.address === j) - 4}`).join(', '))
