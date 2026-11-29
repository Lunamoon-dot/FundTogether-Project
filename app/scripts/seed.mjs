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
const accounts = Array.from({ length: 12 }, (_, addressIndex) =>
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

async function create(from, title, summary, category, links, milestones, feeBps = 100n) {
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
    feeBps,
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
  await tx(creator, 'escrow', 'submitEvidence', [id, JSON.stringify({ version: 1, note, items })])
  return currentCase(id)
}

async function currentCase(id) {
  const campaign = await read('escrow', 'getCampaign', [id])
  return (await read('escrow', 'getMilestones', [id]))[campaign.current].caseId
}

/** Every Judge claims a seat; the three lowest tickets keep theirs. Returns once the claim
 *  period is over and the court is seated. */
async function draw(caseId) {
  for (let judge = 5; judge <= 11; judge++) {
    try {
      await tx(judge, 'court', 'claimSeat', [caseId])
    } catch {
      // a worse ticket than the three already seated
    }
  }
  const { drawDeadline } = await read('court', 'getCase', [caseId])
  const now = (await client.getBlock()).timestamp
  if (drawDeadline > now) await warp(Number(drawDeadline - now))
  const seated = await read('court', 'getCase', [caseId])
  if (seated.seats !== 3) throw new Error(`could not seat a court for case ${caseId}`)
  return seated.judges
}

const REASONS = { [PASS]: 'Đã mở từng đường dẫn; mọi tiêu chí đều đạt.', [FAIL]: 'Có tiêu chí chưa đạt theo bằng chứng đã nộp.' }

/** Seats a court, has every Judge commit and reveal the given votes, then settles: the
 *  ruling is now open to appeal (or, for an appeal court, final). */
async function rule(id, caseId, votes) {
  const judges = await draw(caseId)
  const salts = judges.map((judge) => keccak256(toHex(`${caseId}:${judge}`)))
  for (let i = 0; i < 3; i++) {
    const commitment = await read('court', 'hashVote', [caseId, judges[i], votes[i], salts[i]])
    await tx(judges[i], 'court', 'commit', [caseId, commitment])
  }
  for (let i = 0; i < 3; i++) {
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

/** Appeals the ruling on the current milestone and returns the appeal court's case. */
async function appeal(from, id) {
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

// --- B: fails review twice and refunds --------------------------------------------------
const icons = await create(CREATOR, 'Bộ icon mã nguồn mở cho ứng dụng giáo dục', 'Một bộ 120 icon SVG, giấy phép MIT.', 'DESIGN',
  ['https://example.org/icons'],
  [{ title: 'Phát hành 120 icon', budget: 300n, criteria: ['Repo công khai có đúng 120 tệp SVG', 'Tệp LICENSE là MIT', 'Có trang xem trước mọi icon'] }])
await contribute(BACKER_C, icons, 300n)
await rule(icons, await submit(icons, 'Bản phát hành đầu.', [{ type: 'URL', url: 'https://example.org/icons/v1' }]), [FAIL, FAIL, PASS])
await finalize(icons)
await rule(icons, await submit(icons, 'Đã bổ sung trang xem trước.', [{ type: 'URL', url: 'https://example.org/icons/v1.1' }]), [FAIL, PASS, FAIL])
// The creator appeals the second FAIL; the appeal court agrees with the first, so the
// creator's bond pays for it.
await rule(icons, await appeal(CREATOR, icons), [FAIL, FAIL, FAIL])
let campaign = await read('escrow', 'getCampaign', [icons])
expect(campaign.state === 4 && campaign.refundPool === 282n * USDC, 'two FAIL rulings refund 300 minus six fees')
expect((await read('escrow', 'bondCredit', [accounts[CREATOR].address])) === 0n, 'a lost appeal costs its bond')

// --- C: still raising money -------------------------------------------------------------
const docs = await create(BACKER_B, 'Bản dịch tiếng Việt tài liệu Solidity', 'Dịch và duy trì bản tiếng Việt của tài liệu chính thức.', 'CONTENT',
  ['https://example.org/solidity-vi'],
  [
    { title: 'Dịch phần ngôn ngữ', budget: 400n, criteria: ['Mọi trang trong mục Language Description có bản dịch', 'Trang dựng được, không còn liên kết hỏng'] },
    { title: 'Dịch phần nội tại và bảo mật', budget: 350n, criteria: ['Mọi trang trong mục Internals và Security có bản dịch'] },
  ])
await contribute(BACKER_A, docs, 300n)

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
expect(escrowBalance === (282n + 300n + 400n) * USDC, 'escrow holds exactly what it still owes')
console.log(`Đã nạp 3 campaign: #${icons} hoàn tiền, #${docs} đang gọi vốn, #${lib} đang chờ tòa #${openCase}.`)
console.log('Judge của tòa đang mở:', seated.map((j) => `Judge ${accounts.findIndex((a) => a.address === j) - 4}`).join(', '))
