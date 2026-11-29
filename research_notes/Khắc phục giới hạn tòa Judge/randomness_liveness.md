# Randomness không thiên lệch và liveness cho việc chọn hội đồng 3 người trên EVM không có prevrandao (trạng thái 29/11/2026)

> Ghi chú phương pháp: ngoài tài liệu công khai, nhiều dữ kiện về Arc dưới đây được **tự kiểm chứng trực tiếp qua JSON-RPC công khai ngày 2026-11-29** (`https://rpc.testnet.arc.io`, chain ID 5042002 và `https://rpc.mainnet.arc.io`, chain ID 5042). Các mục đó ghi rõ "tự đo". Host cũ `rpc.testnet.arc.network` không còn phân giải DNS từ máy nghiên cứu; tài liệu chính thức hiện nằm ở `docs.arc.io`.
> Ký hiệu giới hạn cần khắc phục: (a) proposer thiên lệch block hash; (b) seed phải ghi trong ~70 phút; (c) Judge phải online để claim; (d) tòa lộ trước khi bỏ phiếu; (e) không reveal làm hỏng tòa.

## 1. drand / League of Entropy làm nguồn randomness on-chain

### Takeaway
drand `evmnet` (BN254, chữ ký 64 byte trên G1, chu kỳ 3 giây, unchained) kiểm chứng được ngay trong Solidity bằng precompile 0x08: tôi đã xác minh một beacon evmnet thật trên cả Arc testnet lẫn mainnet (pairing trả về 1), chi phí toàn bộ khoảng 160k gas (≈ 0,003 USDC ở 20 gwei). Mẫu "cam kết một round tương lai, ai nộp chữ ký sau cũng được, không hết hạn" là hợp lý và xóa đồng thời (a) và (b), nhưng với hợp đồng bất biến phải có đường lui vì: không có thư viện verifier nào đã audit, công ty bảo trì drand (Randamu) đã đóng cửa tháng 2/2026, và public key bị hard-code vĩnh viễn.

### Cited Findings
**Các mạng đang chạy (đo ngày 2026-11-29)**
- API chính thức liệt kê đúng ba beacon: `evmnet`, `quicknet`, `default`; không thấy mạng mainnet nào mới hơn — [api.drand.sh/v2/beacons](https://api.drand.sh/v2/beacons)
- `evmnet`: scheme `bls-bn254-unchained-on-g1`, period 3 s, genesis_time 1727521075 (2024-09-28 10:57:55 UTC), chain_hash `04f1e9062b8a81f848fded9c12306733282b2727ecced50032187751166ec8c3`, public key G2 128 byte `07e1d1d335df83fa98462005690372c643340060d205306a9aa8106b6bd0b382 0557ec32c2ad488e4d4f6008f89a346f18492092ccc0d594610de2732c8b808f 0095685ae3a85ba243747b1b2f426049010f6b73a0cf1d389351d5aaaa1047f6 297d3a4f9749b33eb2d904c9d9ebf17224150ddd7abd7567a9bec6c74480ee0b`; chữ ký 64 byte (x‖y trên G1) — [evmnet /info](https://api.drand.sh/v2/beacons/evmnet/info)
- `quicknet`: scheme `bls-unchained-g1-rfc9380` (BLS12-381, chữ ký 48 byte nén trên G1, public key 96 byte trên G2), period 3 s, genesis_time 1692803367 (2023-08-23 15:09:27 UTC), chain_hash `52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971`, public key `83cf0f2896adee7eb8b5f01fcad3912212c437e0073e911fb90022d3e760183c8c4b450b6a0a6c3ac6a5776a2d1064510d1fec758c921cc22b0e17e63aaf4bcb5ed66304de9cf809bd274ca73bab4af5a6e9c76a4bc09e76eae8991ef5ece45a` — [quicknet /info](https://api.drand.sh/v2/beacons/quicknet/info)
- `default`: scheme `pedersen-bls-chained` (BLS12-381, chữ ký 96 byte trên G2, có `previous_signature` nên là chained), period 30 s, genesis_time 1595431050 (2020-07-22 15:17:30 UTC), chain_hash `8990e7a9aaed2ffed73dbd7092123d6f289930540d7651336225dc172e51b2ce`, public key G1 48 byte `868f005eb8e6e4ca0a47c8a77ceaa5309a47978a7c71bc5cce96366b5d7a569937c529eeda66c7293784a9402801af31` — [default /info](https://api.drand.sh/v2/beacons/default/info)
- Ánh xạ round ↔ thời gian khớp với quan sát: `time(round) = genesis_time + (round − 1) × period`, tức `round(t) = floor((t − genesis_time) / period) + 1`. Lúc đồng hồ máy là 1795941373, round mới nhất là evmnet 22806766 (công thức cho 1795941370), quicknet 34379336 (1795941372), default 6683678 (1795941360) — [evmnet rounds/latest](https://api.drand.sh/v2/beacons/evmnet/rounds/latest), [đặc tả drand](https://docs.drand.love/docs/specification/)
- Cả ba beacon vẫn đang phát round đúng giờ vào ngày 2026-11-29 (quan sát trên) dù công ty bảo trì đã đóng cửa — [api.drand.sh](https://api.drand.sh/v2/beacons/quicknet/rounds/latest)

**Chi phí gas khi verify trong Solidity**
- Số đo của drand bằng `forge snapshot` (bài 26/08/2025): BN254 (evmnet) 158.250 gas verify + 1.024 gas calldata = 159.274; BLS12-381 không nén 130.028 + 1.536 = 131.564; BLS12-381 nén (quicknet) 139.812 + 768 = 140.580. Bài viết nói BLS12-381 dùng "up to 20% less gas for verification" so với BN254 và hợp đồng mẫu "has not been audited by a third party firm", "is not meant to be used or integrated in real use cases" — [drand blog 2025-08-26](https://docs.drand.love/blog/2025/08/26/verifying-bls12-on-ethereum)
- Precompile pairing BN254 tốn 34.000·k + 45.000 gas, tức 113.000 gas cho 2 cặp — [EIP-1108](https://eips.ethereum.org/EIPS/eip-1108)
- Tự đo trên Arc: `eth_estimateGas` cho một giao dịch gọi thẳng 0x08 với 2 cặp (384 byte) là 140.114 gas với vector chuẩn và 141.199 gas với beacon thật (gồm 21.000 gas nền + calldata + 113.000) — [RPC Arc mainnet](https://rpc.mainnet.arc.io), [RPC Arc testnet](https://rpc.testnet.arc.io)
- EIP-2537 đặt 7 precompile BLS12-381 ở 0x0b–0x11 (G1ADD, G1MSM, G2ADD, G2MSM, PAIRING_CHECK, MAP_FP_TO_G1, MAP_FP2_TO_G2) — [EIP-2537](https://eips.ethereum.org/EIPS/eip-2537)

**Tự kiểm chứng đầu-cuối trên Arc (2026-11-29)**
- Beacon evmnet round 22806897 (chữ ký `27d420d7…74316e`) được kiểm bằng precompile của Arc: tính `m = keccak256(round dạng uint64 big-endian)`, hash-to-curve G1 theo RFC 9380 (expand_message_xmd với Keccak-256, khối 136 byte, DST `BLS_SIG_BN254G1_XMD:KECCAK-256_SVDW_RO_NUL_`, ánh xạ SVDW với Z = 1, cộng hai điểm bằng 0x06), rồi gọi 0x08 với `e(H(m), PK) · e(−σ, G2_gen)`. Kết quả `0x…01` trên cả testnet lẫn mainnet. Public key lấy **nguyên thứ tự byte** từ `/info` làm điểm G2 theo mã hóa EVM; đảo thứ tự (c0/c1) thì precompile báo lỗi — [RPC Arc mainnet](https://rpc.mainnet.arc.io), [RPC Arc testnet](https://rpc.testnet.arc.io), [evmnet /info](https://api.drand.sh/v2/beacons/evmnet/info)

**Thư viện verifier mã nguồn mở**
- `randa-mu/bls-solidity`: giấy phép MIT; `src/libraries/BLS.sol` (BN254, dựa trên bls-bn254 của Kevin Charm), `src/libraries/BLS2.sol` (BLS12-381 qua EIP-2537, có nén điểm G1), demo `QuicknetRegistry.sol` và `EvmnetRegistry.sol` ("permissionlessly verify drand quicknet and evmnet signatures and store their hash"), triển khai qua deterministic deployment proxy của Arachnid. README ghi "Experimental, unaudited cryptographic code. Use at your own risk." Repo bị **archive ngày 20/07/2026**, không có release/tag — [randa-mu/bls-solidity](https://github.com/randa-mu/bls-solidity)
- `kevincharm/bls-bn254`: giấy phép MIT; BLS trên BN254 trong Solidity với "constant-time hash-to-curve using … the general Shallue-van de Woestijne encoding" theo RFC 9380 §6.6.1; kèm thư viện JS — [kevincharm/bls-bn254](https://github.com/kevincharm/bls-bn254)
- `frogworksio/anyrand`: "VRF for any EVM, powered by drand & the League of Entropy"; repo có thư mục `audits`, cấu hình Hardhat cho base, scroll, scrollSepolia — [frogworksio/anyrand](https://github.com/frogworksio/anyrand). Tài liệu ghi "Anyrand is in developer preview", mọi node của mạng drand mà Anyrand đang dùng do một operator chạy, sẽ chuyển sang mạng League of Entropy chính thức và địa chỉ hợp đồng sẽ đổi — [anyrand docs](https://anyrand-docs.pages.dev)
- Đã có một verifier evmnet của bên thứ ba triển khai sẵn trên Arc: `D20BeaconVerifier` tại `0xd20dA01Aa16AeD6b77Cd8DDb869151802599100a` (mainnet và testnet); dự án tự ghi "The contracts have not had an external security audit" — [d20dao/d20-sdk](https://github.com/d20dao/d20-sdk). Tự đo: địa chỉ này có 8.591 byte code trên cả hai mạng — [RPC Arc mainnet](https://rpc.mainnet.arc.io)

**Lịch sử liveness**
- Nguồn cấp trạng thái có 25 mục từ 25/09/2024 đến 22/04/2026; **không mục nào ghi nhận ngừng sinh beacon**. Sự cố thật chỉ ở lớp API/relay: 17/12/2025 `api.drand.sh` trả 502 khoảng 5,5 giờ (api2, api3 vẫn chạy); 22/04/2026 relay lỗi khoảng 21 phút (`/latest` và API v2 lỗi, gọi theo số round không ảnh hưởng); 04/12/2024 `/latest` trả round cũ do cache khoảng 7,5 giờ. Lễ resharing quicknet 23/12/2025 hoàn tất, "randomness generation unaffected" — [status.drand.love history](https://status.drand.love/history.atom)
- Trang trạng thái ghi mainnet League of Entropy 100,0% uptime trong 90 ngày tính đến 28/02/2026 — [status.drand.love](https://status.drand.love)
- Sự cố testnet 21/02/2024: mạng test chậm 45 phút, lễ ceremony bị hủy (không phải mainnet; qua tóm tắt tìm kiếm) — [drand retro testnet outage](https://docs.drand.love/blog/retro-drand-testnet-outage-2024-02-21), [drand post-mortem ceremony](https://docs.drand.love/blog/2024/02/23/testnet-ceremony-post-mortem)
- Có một bài "drand v2.0 security post-mortem" (21/03/2025) về sự cố lớp điều khiển gRPC "in production" (chưa đọc chi tiết) — [drand blog](https://docs.drand.love/blog)

**Mô hình tin cậy và quản trị**
- quicknet "started with 18 organizations running 22 nodes"; nếu một ngưỡng node độc hại thì "they could generate all future random values and decrypt future timelock ciphertexts"; "Our cryptography does not use quantum-resistant algorithms" — [drand timelock docs](https://docs.drand.love/docs/timelock-encryption/)
- Ngưỡng lúc ra mắt quicknet được nêu là 12 trên 22 node (qua tóm tắt tìm kiếm, chưa đọc nguyên văn) — [quicknet is live](https://drand.love/blog/2023/10/16/quicknet-is-live)
- Trang League of Entropy hiện liệt kê 15 tổ chức mainnet: Cloudflare, Ethereum Foundation, QRL, Automata Network, University of Chile, ChainSafe, C4DT, DIA, EPFL DEDIS, Protocol Labs, Emerald Onion, UCL, Lucerne University of Applied Sciences and Arts, Chengdu University of Information Technology, Polytechnic University of Catalonia; không nêu ngưỡng — [drand.love/loe](https://www.drand.love/loe)
- evmnet là beacon "special" ra mắt 2024 dùng BN254 để tương thích nhiều chain hơn; tương lai do League of Entropy quyết định, "no plan to wind it down as long as there is interest" — [drand blog 2025-08-26](https://docs.drand.love/blog/2025/08/26/verifying-bls12-on-ethereum)
- Randamu (công ty đứng sau drand và dcipher): "The company wasn't able to secure the require funding to continue operations and was shutdown in February 2026." Tổ chức GitHub bị archive ngày 20/07/2026, "It is no longer maintained"; các repo bls-solidity, blocklock-solidity, dcipher đều là public archive — [github.com/randa-mu](https://github.com/randa-mu)
- Nếu mạng ngừng hẳn, các thành viên sẽ xóa khóa; ciphertext tạo sau đó "would be un-decryptable until quantum computers can break them" — [drand timelock docs](https://docs.drand.love/docs/timelock-encryption/)

### Inferences
- Mẫu "cam kết round tương lai" đề xuất: khi mở vụ, lưu `R = (block.timestamp − 1727521075) / 3 + 1 + margin`; về sau bất kỳ ai gọi `fixSeed(caseId, sigX, sigY)`; hợp đồng verify chữ ký của round R rồi đặt `seed = keccak256(sig, caseId)`. Vì chữ ký BLS ngưỡng là **duy nhất và tất định** cho mỗi round, người nộp không chọn được giá trị, nộp muộn bao lâu cũng ra cùng một seed, nên không còn hết hạn và không còn re-roll. Proposer của Arc không ảnh hưởng được seed.
- Các kiểu hỏng cần thiết kế trước: (1) evmnet bị ngừng hoặc đổi khóa nhóm → vụ không bao giờ có seed; cần đường lui có điều kiện thời gian dài (ví dụ sau N ngày không có chữ ký hợp lệ thì cho phép đường block hash). Đường lui này khó bị lợi dụng vì chừng nào drand còn sống thì bất kỳ ai, kể cả bên đối lập, đều nộp được chữ ký. (2) `block.timestamp` do validator đặt: nếu proposer ghi timestamp lùi về quá khứ thì round mục tiêu có thể đã công bố → cần `margin` lớn hơn độ lệch timestamp tối đa (chưa rõ giới hạn của Arc, xem Gaps). (3) Một ngưỡng thành viên League of Entropy thông đồng biết trước mọi round tương lai. (4) Lỗi cài đặt hash-to-curve hoặc DST: phải có test vector thật (tham số ở mục "Tự kiểm chứng" đã chạy đúng). (5) Relay HTTP sập không chặn được ai, vì chữ ký lấy được từ bất kỳ relay nào và sự cố lịch sử chỉ ở lớp relay.
- Không nên chấp nhận song song hai beacon (evmnet hoặc quicknet tùy người nộp) vì như vậy người nộp có hai lựa chọn seed; nếu dùng beacon thứ hai thì chỉ làm đường lui theo thứ tự cố định.
- quicknet cũng verify được trên Arc vì precompile EIP-2537 có mặt (mục 2), rẻ hơn khoảng 12% theo số đo của drand và có lịch sử dài hơn (từ 08/2023, 22 node lúc đầu). Solidity 0.8.24 biên dịch cho Cancun vẫn gọi được vì precompile chỉ là `staticcall` tới địa chỉ, không cần opcode mới.
- Chi phí trên Arc: khoảng 160k gas verify + 21k nền + 20k SSTORE ≈ 200k gas ≈ 0,004 USDC ở base fee 20 gwei (giả định USDC native tính 18 chữ số thập phân; phù hợp với công thức phí của một dịch vụ bên thứ ba trên Arc ở mục 2).

### Gaps
- Không tìm thấy verifier drand nào **đã audit** dùng cho production; bls-solidity tự ghi là thử nghiệm và đã bị archive. Giấy phép cụ thể và nội dung thư mục `audits` của anyrand chưa đọc được.
- Không tìm thấy repo/quickstart "drand/evmnet" riêng.
- Chưa rõ ai đang bảo trì drand và điều phối League of Entropy sau khi Randamu đóng cửa (blog drand không có bài nào năm 2026), cũng như số node và ngưỡng hiện tại của riêng evmnet.
- Chưa đo gas của một hợp đồng verifier hoàn chỉnh triển khai trên Arc (mới đo riêng lời gọi precompile); con số 158.250 là của drand trên Ethereum.

## 2. Arc hỗ trợ precompile nào, đang ở hard fork nào, và có dịch vụ randomness nào

### Takeaway
Arc mainnet (chain ID 5042, ra mắt công khai 16/09/2026) và testnet đều có đủ precompile BN254 (0x06–0x08) lẫn BLS12-381 theo EIP-2537 (0x0b–0x11); tài liệu chính thức nói Arc lấy **Osaka** làm mốc. Tài liệu Arc chỉ nói "No onchain randomness. Use an oracle or verifiable random function (VRF)" mà không nêu nhà cung cấp nào; Chainlink VRF, Pyth Entropy và Supra dVRF đều **không** có Arc trong danh sách mạng hỗ trợ.

### Cited Findings
**Hard fork và khác biệt EVM**
- "Arc targets the **Osaka** hard fork as its baseline, including features such as EIP-7702 (set-code transactions)"; Arc còn đưa sớm EIP-7708 của Amsterdam — [docs.arc.io EVM compatibility](https://docs.arc.io/arc/references/evm-compatibility)
- Mâu thuẫn nguồn: theo tóm tắt kết quả tìm kiếm, một số trang cũ hơn của Arc vẫn ghi mốc là Prague; trang hiện hành ghi Osaka nên coi Osaka là mốc hiện tại — [docs.arc.network EVM compatibility](https://docs.arc.network/arc/concepts/evm-compatibility)
- PREVRANDAO "Always returns `0`"; tác động: "No onchain randomness. Use an oracle or verifiable random function (VRF)."; "the EIP-2935 block-hash-history contract is deployed and functional, unlike the EIP-4788 beacon-roots contract"; "Don't treat the beacon-roots oracle as functional or as a randomness source." — [docs.arc.io EVM differences](https://docs.arc.io/build/evm-differences.md)
- "Block timestamps are non-decreasing, not strictly increasing"; "Transactions finalize on inclusion"; giao dịch có `maxFeePerGas` dưới 20 gwei bị mempool bỏ qua — [docs.arc.io EVM differences](https://docs.arc.io/build/evm-differences.md)
- Mainnet công khai ra mắt 16/09/2026 — [Arc blog](https://www.arc.io/blog/arc-mainnet-goes-live-on-september-16-2026), [The Block](https://www.theblock.co/news/ecosystems/2026-09-16-circle-launches-arc-mainnet-with-blackrock-and-visa-among-validators-mints-10-billion-arc-tokens-415250)

**Tự đo qua RPC ngày 2026-11-29 (kết quả giống nhau trên testnet và mainnet)**
- `eth_chainId`: testnet `0x4cef52` (5042002), mainnet `0x13b2` (5042); `web3_clientVersion` = `arc/v1`; gasLimit khối 30.000.000; baseFeePerGas 20 gwei — [RPC Arc testnet](https://rpc.testnet.arc.io), [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- BN254: 0x06 (G+G) và 0x07 (2·G) trả đúng điểm `(0x0306…fd3, 0x15ed…a2c4)`; 0x08 trả 1 cho `e(G1,G2)·e(−G1,G2)` và 0 cho `e(G1,G2)²` — [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- BLS12-381 (EIP-2537): 0x0b G1ADD(∞,∞) trả 128 byte 0; 0x10 MAP_FP_TO_G1(0) trả điểm 128 byte; 0x11 MAP_FP2_TO_G2(0) trả điểm 256 byte; 0x0f báo `PrecompileError` với input sai độ dài (tức có tồn tại); `eth_estimateGas` của 0x10 là 27.100 — [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- 0x0a (KZG point evaluation) tồn tại (báo `PrecompileError` với input sai). 0x100 (P256VERIFY) có dấu hiệu tồn tại: estimateGas 28.887 so với 22.936 cho địa chỉ trống cùng calldata, nhưng chưa thử vector hợp lệ — [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- `mixHash` của khối mới nhất bằng 0 và opcode PREVRANDAO trả 0 (gọi `eth_call` với state override) trên **cả mainnet** — [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- Hợp đồng EIP-2935 có code tại `0x0000F90827F1C53a10cb7A02335B175320002935` trên cả hai mạng; địa chỉ EIP-4788 `0x000F3df6D732807Ef1319fB7B8bB8522d0Beac02` không có code — [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- Thời gian khối đo được: testnet 508 ms (100k khối) và 509 ms (2 triệu khối); mainnet 506 ms và 507 ms. Khối 0 của mainnet có timestamp 1778544000 (2026-05-12), khối 1 là 1778853531 (2026-05-15); khối 0 testnet 1757515087 (2025-09-10) — [RPC Arc mainnet](https://rpc.mainnet.arc.io), [RPC Arc testnet](https://rpc.testnet.arc.io)
- Deterministic deployment proxy của Arachnid (`0x4e59b44847b379578588920cA78FbF26c0B4956C`) có code (69 byte) trên cả hai mạng — [RPC Arc mainnet](https://rpc.mainnet.arc.io)

**Đồng thuận và tập validator**
- Malachite, "a high-performance, open source implementation of the Tendermint Byzantine Fault Tolerant (BFT) protocol"; Proof-of-Authority có cấp phép: "Validators are selected, known institutions with compliance obligations and operational guarantees"; "Block production rotates among validators to ensure fairness and liveness"; an toàn khi dưới 1/3 validator lỗi; lộ trình nhắc "a potential transition from Proof-of-Authority to permissioned Proof-of-Stake" và multi-proposer — [docs.arc.io consensus layer](https://docs.arc.io/arc/concepts/consensus-layer.md)
- 11 tổ chức sáng lập cùng Circle làm validator: BlackRock, DTCC, Galaxy, ICE, Mastercard, MoneyGram, SBI Group, Standard Chartered, Sumitomo, Visa và Global Payments (Decrypt ghi Worldpay thay cho Global Payments) — [The Defiant](https://thedefiant.io/converge/blockchains/circle-names-blackrock-visa-ice-and-dtcc-among-11-founding-arc-validators), [Decrypt](https://decrypt.co/378374/circle-launches-arc-mainnet-with-blackrock-dtcc-and-visa-as-validators)

**Dịch vụ randomness trên Arc**
- Trang Oracles của Arc chỉ nêu Chainlink, Chronicle, Pyth, RedStone, Stork cho dữ liệu giá; không nhắc randomness hay VRF — [docs.arc.io oracles](https://docs.arc.io/arc/tools/oracles.md)
- Chainlink VRF v2.5 chỉ hỗ trợ Arbitrum, Avalanche, Base, BNB Chain, Ethereum, OP, Polygon, Ronin, Soneium và testnet tương ứng; **không có Arc** — [Chainlink VRF supported networks](https://docs.chain.link/vrf/v2-5/supported-networks.md)
- Chainlink có mặt trên Arc mainnet với Data Feeds (changelog 09/09/2026), Data Streams và CCIP, không nhắc VRF — [Chainlink changelog](https://dev.chain.link/changelog/data-feeds-expands-to-arc-mainnet), [Crypto Briefing](https://cryptobriefing.com/chainlink-expands-arc-mainnet-mova-chain/)
- Pyth Entropy: tệp triển khai liệt kê 43 chain, không có mục nào chứa "arc" — [pyth-crosschain EvmEntropyContracts.json](https://raw.githubusercontent.com/pyth-network/pyth-crosschain/main/contract_manager/src/store/contracts/EvmEntropyContracts.json)
- Supra dVRF: 24 mainnet và 36 testnet, không có Arc — [Supra dVRF networks](https://docs.supra.com/oracles/dvrf/networks)
- Gelato VRF dùng drand làm nguồn ngẫu nhiên — [Arbitrum docs về Gelato VRF](https://docs.arbitrum.io/for-devs/third-party-docs/Gelato/gelato-vrf)
- Randamu/dcipher: công ty đóng cửa 02/2026, repo archive 20/07/2026 — [github.com/randa-mu](https://github.com/randa-mu); `randomness-solidity` (MIT, archive) không liệt kê mạng nào trong README — [randa-mu/randomness-solidity](https://github.com/randa-mu/randomness-solidity)
- D20DAO VRF (bên thứ ba) có trên Arc: Coordinator proxy mainnet `0xd20da057469C45928912d983F45790C41e290571`, testnet `0xd20DA0FF9087d053f0291524Eac12abA1ADBd945`; EpochEntropy proxy mainnet `0xd20Da048C1A68fa3Bc0B5f5Bc454D1530062C82D`, testnet `0xD20Da00B47A7cD2211dC4683E306913b05903756`. Cơ chế: khóa VRF secp256k1 cố định của operator cộng drand evmnet; "ERC1967 endpoints with owner-authorized UUPS upgrades", "The owner can upgrade either implementation, which can change any behavior"; owner mainnet là Safe `0xB57f656149749eff6b496dF090336491f977E744`; phí `max(minFee, feeMultiplier × baseFee × (fulfillGasOverhead + callbackGasLimit))`, từ 18/09/2026 tối thiểu 0,02 USDC, hệ số 3, overhead 300.000 gas; "The contracts have not had an external security audit"; mã nguồn coordinator ghi "Prototype: not audited or validated on Arc" — [d20dao/d20-sdk](https://github.com/d20dao/d20-sdk). Tự đo: Coordinator proxy có code (163 byte) trên đúng mạng của nó, cả mainnet lẫn testnet; chưa kiểm hai EpochEntropy proxy — [RPC Arc mainnet](https://rpc.mainnet.arc.io), [RPC Arc testnet](https://rpc.testnet.arc.io)

### Inferences
- Vì cả hai họ precompile đều có, lựa chọn evmnet (BN254) hay quicknet (BLS12-381) trên Arc là lựa chọn về độ tin cậy mạng và thư viện, không phải về khả năng kỹ thuật.
- Không dịch vụ VRF lớn nào chạy trên Arc; dịch vụ duy nhất tìm thấy (D20DAO) có owner nâng cấp được và operator giữ khóa, nên trái ràng buộc "không admin, không máy chủ". Đường khả thi không phụ thuộc bên vận hành là tự verify chữ ký drand trong hợp đồng.
- Với Tendermint/Malachite có finality tức thời, block hash không thể bị reorg, nhưng proposer của đúng khối đó (1 trong khoảng 12 tổ chức) có thể thử nhiều biến thể khối trước khi đề xuất mà không mất gì; đây là suy luận từ cơ chế, chưa có nguồn đo.

### Gaps
- Tài liệu Arc không có danh sách precompile chính thức; kết luận về precompile dựa hoàn toàn vào tự đo.
- Gelato VRF: trang danh sách mạng không tải được (chứng chỉ hết hạn) nên chưa xác nhận có Arc hay không. API3 QRNG: không tìm được trạng thái hiện tại lẫn việc hỗ trợ Arc. Trang địa chỉ Pyth Entropy tải động; kết luận dựa trên tệp trong repo.
- Chưa rõ số validator chính xác đang hoạt động, cách xoay vòng proposer (round-robin hay theo trọng số) và giới hạn lệch timestamp của Arc.
- `docs.dcipher.network` không phân giải được DNS ngày 2026-11-29, nên không xác minh được dcipher còn chạy hay đã từng hỗ trợ Arc.

## 3. Các nguồn randomness tối thiểu tin cậy khác (RANDAO+VDF, commit–reveal, block hash tương lai)

### Takeaway
Không lựa chọn "thuần on-chain" nào tốt hơn drand cho bối cảnh này: commit–reveal giữa người tham gia vẫn có vấn đề người reveal cuối, VDF chưa thực dụng trên EVM, và block hash luôn bị proposer chi phối. Block hash từ tập validator có cấp phép là tiền lệ có thật trong sản phẩm tòa phi tập trung (Kleros v2 có `BlockhashRNG`), nhưng tôi không tìm thấy audit hay phân tích nào khẳng định nó chấp nhận được.

### Cited Findings
- Tài liệu Solidity: "Do not rely on `block.timestamp` or `blockhash` as a source of randomness, unless you know what you are doing."; "You can only access the hashes of the most recent 256 blocks, all other values will be zero." — [Solidity docs](https://docs.soliditylang.org/en/latest/units-and-global-variables.html)
- Người reveal cuối trong commit–reveal thấy mọi giá trị khác rồi mới quyết định có mở hay không; cơ chế commit-reveal-punish phạt tiền người không mở nhưng "requires locking up capital"; bài Commit-Reveal² (2025) đề xuất ngẫu nhiên hóa thứ tự reveal để khó chiếm vị trí cuối — [Commit-Reveal² (arXiv 2504.03936)](https://arxiv.org/html/2504.03936v2)
- Slide RWC 2025: VDF là hướng hiện đại nhưng "not considered to be in a practical level considering the gas cost and ASIC chips provision"; RANDAO của Ethereum dùng từ 2020 và việc giữ lại khối có thể có lợi cho proposer — [RWC 2025 slides](https://iacr.org/submit/files/slides/2025/rwc/rwc2025/69/69_slides.pdf)
- "Forking the RANDAO" (ePrint 2025/037): validator có thể fork bỏ khối trung thực để lái kết quả RANDAO; đo trên mainnet "revealed no statistically significant traces of these attacks to date"; các biện pháp ngắn hạn không giải quyết triệt để tính thiên lệch — [ePrint 2025/037](https://eprint.iacr.org/2025/037), [ethresear.ch](https://ethresear.ch/t/forking-the-randao-manipulating-ethereums-distributed-randomness-beacon/21414)
- Selfish mixing: người chơi duy lý giữ lại khối khi kết quả RANDAO bị thao túng có lợi hơn — [ethresear.ch](https://ethresear.ch/t/selfish-mixing-and-randao-manipulation)
- Tiền lệ: `BlockhashRNG` của Kleros v2 (MIT) trả `blockhash(block.number - 1)` tại lần đọc đầu tiên sau `lookaheadTime` rồi lưu lại ("Allows saving the random number for use in the future. It allows the contract to retrieve the blockhash even after the time window."); hợp đồng không bàn tới rủi ro block producer — [kleros-v2 BlockhashRNG.sol](https://raw.githubusercontent.com/kleros/kleros-v2/dev/contracts/src/rng/BlockhashRNG.sol)
- Một bài 2025 về hợp đồng hối lộ thao túng đồng thuận có dùng lịch sử block hash EIP-2935 (8.191 khối) — [arXiv 2509.17185](https://arxiv.org/pdf/2509.17185)

### Inferences
- Chi phí thiên lệch theo loại proposer: ở PoW hoặc PoS không cấp phép, bỏ một khối là mất phần thưởng khối, nên có "giá" cho mỗi lần re-roll. Ở Arc, proposer có thể đổi thứ tự giao dịch hoặc nội dung khối để thử nhiều block hash trước khi đề xuất, không mất gì và không ai phát hiện được; rào cản duy nhất là danh tiếng và nghĩa vụ tuân thủ của 12 tổ chức tài chính. Với vụ giá trị nhỏ, rủi ro thực tế thấp vì chỉ validator đang tới lượt mới làm được và họ không có lợi ích trực tiếp, nhưng đó là giả định tin cậy chứ không phải bảo đảm mật mã.
- `BlockhashRNG` của Kleros còn yếu hơn thiết kế hiện tại ở một điểm: giá trị là hash của khối ngay trước **lần đọc đầu tiên**, nên người gọi chọn được thời điểm. Thiết kế "hash của đúng khối mở vụ" không cho người gọi lựa chọn nào, đó là tính chất nên giữ.
- Commit–reveal giữa các bên tranh chấp để tạo seed (mỗi bên góp một số bí mật) biến bên reveal sau thành người quyết định; phạt cọc chỉ định giá cho việc bỏ cuộc chứ không xóa được, nên không hơn gì drand.
- XOR hash của nhiều khối liên tiếp không giúp gì: proposer của khối cuối vẫn quyết định giá trị cuối.

### Gaps
- Không tìm thấy báo cáo audit hay phân tích nào đánh giá riêng "block hash làm randomness trên chuỗi BFT có validator cấp phép" là chấp nhận được hay không cho giá trị thấp.
- Chưa tìm được nguồn cập nhật về tình trạng nghiên cứu VDF của Ethereum sau 2025.
- Không có số liệu thực nghiệm về chi phí hay tần suất thiên lệch block hash trên các chuỗi Tendermint.

## 4. Bỏ phụ thuộc "phải ghi seed kịp thời" mà không cho re-roll

### Takeaway
Hash của một khối là dữ kiện vĩnh viễn; thứ hết hạn chỉ là đường truy cập rẻ. Trên Arc, EIP-2935 phục vụ đúng các khối [N−8191, N−1] (đo được 4.149–4.161 giây ≈ 69 phút), còn opcode BLOCKHASH chỉ 256 khối (≈ 130 giây). Hai cách xóa hẳn hạn chót: dùng round drand (không bao giờ hết hạn) hoặc cho phép chứng minh block hash cũ bằng chuỗi header RLP (mẫu `storeVerifyHeader` của Chainlink); cả hai đều cho ra cùng một seed bất kể nộp lúc nào nên không tạo re-roll.

### Cited Findings
- EIP-2935: `HISTORY_SERVE_WINDOW = 8191`; đầu mỗi khối hệ thống gọi hợp đồng để ghi `block.parent.hash` vào slot `(block.number−1) % 8191`; `get` revert nếu calldata không phải 32 byte hoặc "For any request outside the range of [block.number-`HISTORY_SERVE_WINDOW`, block.number-1], revert."; "The `BLOCKHASH` opcode semantics remains the same as before."; lời gọi hệ thống không làm ấm địa chỉ nên lần gọi đầu trả phí cold access — [EIP-2935](https://eips.ethereum.org/EIPS/eip-2935)
- Tự đo biên trên Arc (ghim khối N): `get(N−1)` và `get(N−8191)` trả đúng hash của khối tương ứng (đối chiếu `eth_getBlockByNumber`); `get(N)` và `get(N−8192)` revert. Cửa sổ 8.191 khối kéo dài 4.161 giây trên testnet và 4.149 giây trên mainnet — [RPC Arc testnet](https://rpc.testnet.arc.io), [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- Tự đo opcode BLOCKHASH trên Arc (state override): trả hash cho N−1 và N−256; trả 0 cho N−257, N−5000 và cho chính N — [RPC Arc mainnet](https://rpc.mainnet.arc.io)
- Chainlink `BlockhashStore.storeVerifyHeader(n, header)`: "The header is the rlp-encoded blockheader of block n+1. We verify its correctness by checking that it hashes to a stored blockhash, and then extract parentHash to get the n-th blockhash."; parentHash nằm ở vị trí cố định trong header RLP — [chainlink-solidity BlockhashStore.sol](https://cdn.jsdelivr.net/npm/chainlink-solidity@0.1.4/contracts/v0.6/dev/BlockhashStore.sol), [Go bindings](https://pkg.go.dev/github.com/smartcontractkit/chainlink/v2/core/gethwrappers/generated/blockhash_store)
- Tự đo: header khối Arc băm theo chuẩn Ethereum; `keccak256(rlp(21 trường header kiểu Prague))` bằng đúng `hash` của khối trên cả testnet (header 626 byte) và mainnet (625 byte) — [RPC Arc mainnet](https://rpc.mainnet.arc.io), [RPC Arc testnet](https://rpc.testnet.arc.io)
- Mẫu thưởng cho keeper: PoolTogether V5 dùng hai phiên đấu giá cho mỗi lần quay (Start RNG và Finish RNG) theo kiểu reverse Dutch auction, phần thưởng tăng dần đến khi có người gọi, "permissionless and self-sustainable … without any central control points"; có bot mã nguồn mở — [PoolTogether draw auction](https://dev.pooltogether.com/protocol/design/draw-auction), [pt-v5-draw-auction](https://www.github.com/GenerationSoftware/pt-v5-draw-auction)
- Tiền lệ "ưu tiên liveness" của Kleros: `BlockhashRNG` lấy block hash tại thời điểm đọc thay vì khối đã cam kết — [kleros-v2 BlockhashRNG.sol](https://raw.githubusercontent.com/kleros/kleros-v2/dev/contracts/src/rng/BlockhashRNG.sol)
- Chữ ký drand truy xuất theo số round bất kỳ lúc nào; trong các sự cố relay, tra theo số round vẫn nhất quán — [status.drand.love history](https://status.drand.love/history.atom)

### Inferences
- Phương án A (khuyến nghị): seed từ round drand. Không có hạn chót, nên lỗ hổng "người tạo vụ chờ giờ vắng để được quay lại" biến mất về mặt cấu trúc; đồng thời xóa (a).
- Phương án B (giữ block hash, không phụ thuộc bên ngoài), gồm ba lớp: (1) **ghi kèm**: mọi hàm thay đổi trạng thái (stake, claim, commit, reveal, mở vụ khác) tự ghi seed cho vài vụ đang chờ; chi phí mỗi vụ khoảng một lời gọi cold tới hợp đồng 2935 cộng một SSTORE (≈ 25–30k gas). (2) **thưởng**: người mở vụ đặt một khoản thưởng nhỏ trả cho ai gọi `fixSeed`, có thể tăng dần theo thời gian như PoolTogether. (3) **không bao giờ vô hiệu**: quá 69 phút thì ai cũng có thể chứng minh hash của khối mở vụ bằng chuỗi header từ một khối còn trong cửa sổ lùi về khối đích; seed vẫn là giá trị cũ nên không có re-roll, chỉ tốn phí tăng theo độ trễ.
- Ước tính chi phí chuỗi header (chưa đo, giả định Arc áp dụng giá sàn calldata EIP-7623 và trần gas mỗi giao dịch EIP-7825 như Osaka chuẩn): header ≈ 626 byte ≈ 17k gas mỗi header; một giao dịch chở được khoảng 900–1.000 header; lấp một cửa sổ 8.191 khối (69 phút) ≈ 142 triệu gas ≈ 9 giao dịch ≈ 2,8 USDC ở 20 gwei; trễ một ngày (≈ 170.000 khối) ≈ 3 tỷ gas ≈ 59 USDC. Dùng được như biện pháp cuối cùng, không phải đường chính.
- Việc "vô hiệu rồi cho lập lại tòa một lần" chính là nguồn re-roll; nếu vẫn giữ thì nên tịch thu cọc của người mở vụ khi seed hết hạn, vì họ là bên duy nhất hưởng lợi từ lần quay thứ hai.
- Trên chuỗi chỉ có cửa sổ BLOCKHASH 256 khối (không có EIP-2935), với khối 0,5 giây thì hạn chỉ còn khoảng 2 phút, nên bắt buộc phải có ghi kèm, chuỗi header hoặc nguồn ngoài như drand.

### Gaps
- Chưa xác minh Arc có áp dụng EIP-7623 và EIP-7825 hay không; ước tính gas chuỗi header vì thế chỉ là bậc độ lớn.
- Chưa đọc được bản `BlockhashStore` hiện hành của Chainlink (đường dẫn repo trả 404); trích dẫn dựa trên bản v0.6 và Go bindings v2.
- Tham số thưởng cụ thể của PoolTogether V5 chưa kiểm tra; các nguồn là từ 2023–2024.

## 5. Tự nhận ghế hay bốc thăm bắt buộc (self-selection vs drafting)

### Takeaway
Hai mô hình đã chạy thật: Algorand cho thành viên tự biết mình trúng bằng VRF riêng tư và chỉ lộ khi hành động; Kleros bốc thăm trong số người đã stake mà không hỏi từng vụ, khóa stake ngay khi bốc, phạt người không bỏ phiếu và gỡ họ khỏi mọi tòa. Không tìm được tỷ lệ vắng mặt đo lường nào; Kleros chỉ xác nhận định tính rằng có vòng "relatively high rates of no-show jurors".

### Cited Findings
- Algorand: chọn thành viên ủy ban "in a private and non-interactive way", mỗi người tự xác định mình có được chọn hay không bằng VRF của khóa riêng trên dữ liệu công khai; để chống tha hóa thích ứng, thành viên "speak just once" — [Gilad et al., SOSP 2017](https://people.csail.mit.edu/nickolai/papers/gilad-algorand.pdf)
- Kleros v2 `KlerosCore.draw`: hàm `external` không giới hạn người gọi ("Draws jurors for the dispute. Can be called in parts. TRUSTED."), chạy theo `_iterations`, không có bước chấp nhận từng vụ; mỗi lần bốc gọi `sortitionModule.lockStake(drawnAddress, round.pnkAtStakePerJuror)` — [kleros-v2 KlerosCore.sol](https://raw.githubusercontent.com/kleros/kleros-v2/dev/contracts/src/arbitration/KlerosCore.sol)
- Hình phạt Kleros v2: `penalty = (round.pnkAtStakePerJuror * (ONE_BASIS_POINT - coherence)) / ONE_BASIS_POINT`; "The juror is inactive or their balance can't cover penalties anymore, unstake them from all courts." (`forcedUnstakeAllCourts` khi `!disputeKit.isVoteActive(...)`); phạt áp dụng ở bước `execute`, không phải lúc hết kỳ bỏ phiếu — [kleros-v2 KlerosCore.sol](https://raw.githubusercontent.com/kleros/kleros-v2/dev/contracts/src/arbitration/KlerosCore.sol)
- Trong dispute kit, phiếu chưa bỏ có `voted = false`, `isVoteActive` trả false và độ nhất quán bằng 0, tức mất toàn bộ phần stake bị khóa cho vụ đó — [kleros-v2 DisputeKitShutter.sol](https://raw.githubusercontent.com/kleros/kleros-v2/dev/contracts/src/arbitration/dispute-kits/DisputeKitShutter.sol)
- Kleros, "Doges on Trial" (07/11/2018): "In some of the rounds there were relatively high rates of no-show jurors who were selected but didn't vote."; nguyên nhân nêu ra là lỗi giao diện juror (vụ 94 vòng 5) và phí gas Ethereum cao bất thường (vòng 2 các vụ 70–76); không công bố tỷ lệ — [Kleros blog](https://blog.kleros.io/cryptoeconomic-deep-dive-doges-on-trial)
- Kleros thừa nhận commit–reveal có vấn đề phiếu không được reveal, "particularly if users' devices are not turned on during the relevant periods" — [Kleros blog: mechanism design](https://blog.kleros.io/learning-and-improvement-in-kleros-mechanism-design)
- PoolTogether V5 thưởng cho bất kỳ ai thực hiện hộ các bước của giao thức, có bot mã nguồn mở chạy trên GitHub Actions — [PoolTogether draw auction](https://dev.pooltogether.com/protocol/design/draw-auction)

### Inferences
- Giới hạn (c) đến từ việc ghế thuộc về "ai claim", không phải "ai có vé thấp nhất". Ba hướng sửa, theo mức thay đổi tăng dần:
  1. **Claim hộ không cần quyền**: vì vé `keccak256(seed, wallet)` công khai, cho phép bất kỳ ai gọi `claimSeatFor(wallet)` (có thể kèm thưởng nhỏ). Kết quả chỉ còn phụ thuộc thứ tự vé trong số ví đủ điều kiện; người "đang canh" không còn lợi thế. Nghĩa vụ online của Judge lùi về giai đoạn commit.
  2. **Cờ "sẵn sàng" tự chọn**: ví phải bật cờ (có thể kèm hạn làm mới) mới vào danh sách bốc; tương đương stake vào tòa của Kleros. Giảm vắng mặt do người stake rồi bỏ đó.
  3. **Bốc thăm bắt buộc kiểu Kleros** kèm khóa stake, phạt vắng mặt và tự gỡ cờ sẵn sàng. Cần cấu trúc bốc O(log N) (cây sortition) hoặc vẫn dùng vé cộng claim hộ để tránh duyệt toàn bộ danh sách.
- Đánh đổi liveness: bốc bắt buộc chuyển rủi ro từ "người lười mất ghế" sang "tòa thiếu người vì người trúng không tới". Nên có **ghế dự bị theo thứ hạng vé**: nếu ghế chính không commit trong X giờ thì vé kế tiếp được quyền thay, thay vì vô hiệu cả tòa.
- Kinh nghiệm Kleros cho thấy vắng mặt chủ yếu do công cụ và phí, không do động cơ; phí gas trên Arc rất thấp (mục 1) nên yếu tố phí gần như không còn.

### Gaps
- Không tìm thấy tỷ lệ vắng mặt định lượng của Kleros (v1 hay v2) hay của hệ thống tương tự; bài 2018 chỉ nói định tính.
- Chưa có số liệu so sánh liveness giữa tự nhận ghế và bốc bắt buộc trong cùng một hệ thống.
- Chưa tra cứu các mạng keeper bên ngoài (Gelato Automation, Chainlink Automation) có hỗ trợ Arc hay không; dù sao chúng cũng là phụ thuộc vào bên vận hành.

## 6. Giữ bí mật thành viên tòa để chống hối lộ có mục tiêu

### Takeaway
Trong hợp đồng EVM thuần năm 2026, cách khả thi nhất là vé VRF riêng tư: mỗi Judge đăng ký một khóa BLS BN254 và vé là hash của chữ ký tất định trên seed, verify bằng đúng phép pairing của mục 1 (≈ 113k gas precompile, ≈ 160k tổng). ECVRF secp256k1 đắt hơn hoặc cần tham số tính trước; bằng chứng zk thành viên kiểu Semaphore tốn khoảng 286k gas mỗi lần và che được "ai bỏ phiếu gì" chứ không che được "ai ngồi tòa". Bí mật chỉ ngăn được việc **nhắm mục tiêu**, không ngăn được Judge tự nguyện chứng minh phiếu để bán.

### Cited Findings
- Algorand: lựa chọn riêng tư, không tương tác, kẻ tấn công không biết ai được chọn cho tới khi người đó phát thông điệp; mỗi thành viên chỉ phát một lần — [Gilad et al., SOSP 2017](https://people.csail.mit.edu/nickolai/papers/gilad-algorand.pdf)
- `witnet/vrf-solidity` (ECVRF secp256k1, suite `SECP256K1_SHA256_TAI`, VRF-draft-04, MIT, tự ghi "experimental"): `verify` trung bình 1.643.712 gas (1.543.493–1.862.450); `fastVerify` trung bình 150.715 gas (106.360–352.838) nhưng cần tham số tính trước off-chain; `decodeProof` 56.851 gas (đo với solc 0.6.12) — [witnet/vrf-solidity](https://github.com/witnet/vrf-solidity)
- Verify một chữ ký BLS trên BN254 trong Solidity (cùng phép toán với beacon evmnet): 158.250 gas theo số đo của drand — [drand blog 2025-08-26](https://docs.drand.love/blog/2025/08/26/verifying-bls12-on-ethereum)
- Semaphore V4: `validateProof` ước tính 285.622 gas với nhóm 10 thành viên và 285.598 với 30 thành viên (benchmark của HashCloak, bên thứ ba); bản chuyển sang Noir tốn khoảng 2.027.997 gas cho nhóm 100 — [HashCloak Semaphore Noir benchmarks](https://hashcloak.github.io/semaphore-noir-final-report/benchmarks.html)
- Semacaulk: thêm thành viên khoảng 68k gas, verify khoảng 356k gas — [Semacaulk](https://geometryxyz.github.io/semacaulk/print.html)

### Inferences
- Thiết kế vé riêng tư khả thi: lúc stake, Judge đăng ký public key BN254 trên G2 kèm bằng chứng sở hữu khóa; vé = `keccak256(σ)` với `σ = sk · H(seed ‖ caseId)`. Không ai tính được vé của ví khác; hợp đồng kiểm `e(H, PK) · e(−σ, G2) = 1`. Chi phí một lần claim ≈ 160–200k gas ≈ 0,004 USDC trên Arc.
- Để tòa **không lộ trước khi bỏ phiếu**, phải gộp claim với commit: trong một cửa sổ, ứng viên nộp cùng lúc bằng chứng vé và cam kết phiếu; hết cửa sổ, ba vé thấp nhất thành tòa và phiếu của họ đã bị khóa. Khi danh tính lộ ra thì không còn gì để mua, trừ việc mua "không reveal" (xử lý ở mục 7).
- Cái giá: mọi ứng viên có vé tiềm năng phải đọc hồ sơ và commit mà chưa biết có được ngồi không. Giảm bằng ngưỡng kiểu Algorand: chỉ vé dưới ngưỡng τ mới được nộp (kỳ vọng 6–9 ví đủ điều kiện); nếu chưa đủ 3 thì nới τ theo thời gian. Kích thước tập ứng viên trở thành ngẫu nhiên, cần xử lý trường hợp thiếu người.
- Vé riêng tư làm mất khả năng "claim hộ" ở mục 5, vì chỉ chủ khóa tạo được σ. Hai mục tiêu (c) và (d) do đó kéo ngược nhau: hoặc vé công khai và ai cũng claim hộ được, hoặc vé bí mật và Judge phải tự online. Cờ "sẵn sàng" và ghế dự bị vẫn dùng được trong cả hai.
- Bỏ phiếu ẩn danh bằng zk (Semaphore) gây khó cho việc phạt đích danh người vắng mặt, và cần quản lý cây Merkle, trusted setup, sinh bằng chứng trong trình duyệt; với tòa 3 người, tập ẩn danh quá nhỏ để có ý nghĩa.
- Giới hạn nguyên tắc: Judge luôn có thể tự tiết lộ salt hoặc bằng chứng VRF cho người mua. Chống mua phiếu thật sự (receipt-freeness kiểu MACI) cần một bên điều phối giữ khóa, nằm ngoài phạm vi "không admin, không máy chủ".
- Với vụ giá trị nhỏ, gộp claim với commit trên vé công khai (không cần VRF) đã che được tòa cho tới khi phiếu bị khóa nếu ứng viên commit trước khi biết thứ hạng cuối; nhưng vì vé công khai, ai cũng đoán được ba ví có vé thấp nhất, nên chỉ vé riêng tư mới thật sự xử lý (d).

### Gaps
- Không tìm được số gas cho chữ ký vòng (ring signature, LSAG) trong Solidity.
- Chưa tra cứu MACI và các hệ chống thông đồng năm 2026; nhận định về MACI ở trên là kiến thức nền, chưa có nguồn trong đợt nghiên cứu này.
- Số gas Semaphore là ước tính của bên thứ ba, chưa đối chiếu tài liệu chính thức; chưa đo gì trên Arc.
- Chưa có nguồn về chi phí đăng ký khóa và kiểm tra bằng chứng sở hữu khóa BN254 trong Solidity.

## 7. Bỏ giai đoạn reveal bằng mã hóa khóa thời gian hoặc mã hóa ngưỡng

### Takeaway
Mẫu đã triển khai thật (Kleros `DisputeKitShutter`) **không giải mã on-chain**: Judge cam kết hash và đăng kèm bản mã, sau thời điểm mở bất kỳ ai giải mã off-chain rồi nộp phiếu, hợp đồng chỉ so hash. Áp dụng được trên Arc với drand tlock mà không tốn thêm gas mật mã, và biến nghĩa vụ "từng Judge phải quay lại reveal" thành "một người bất kỳ nộp hộ". Nó không loại được Judge cố ý đăng bản mã hỏng, và sao chép phiếu vốn đã bị chặn bởi commit có salt. Shutter chỉ chạy trên Gnosis, không có trên Arc.

### Cited Findings
**drand tlock**
- tlock dùng mã hóa dựa trên định danh với giá trị ngẫu nhiên của một round tương lai làm khóa riêng; mạng chỉ phát giá trị đó đúng giờ, sau đó ai cũng giải mã offline được; tài liệu chỉ nêu quicknet; thư viện: `tlock` (Go), `tlock-js` (TypeScript), ứng dụng web `timevault`, `dee` (Rust) — [drand timelock docs](https://docs.drand.love/docs/timelock-encryption/)
- Giả định an toàn: một ngưỡng node độc hại giải mã sớm được mọi bản mã tương lai; không kháng lượng tử; nếu mạng ngừng thì bản mã tạo sau đó không giải mã được — [drand timelock docs](https://docs.drand.love/docs/timelock-encryption/)
- drand có bài hướng dẫn đấu giá kín với "On-Chain Timelock Encryption" (04/03/2025) — [drand blog](https://docs.drand.love/blog)
- `blocklock-solidity` tự mô tả là thư viện mã hóa và giải mã khóa thời gian on-chain "powered by the dcipher threshold network", hoạt động qua callback giải mã — [blocklock-solidity (pkgstats)](https://www.pkgstats.com/pkg:blocklock-solidity); repo đã archive và công ty vận hành đã đóng cửa 02/2026 — [github.com/randa-mu](https://github.com/randa-mu)

**Shutter**
- Shutter API: đăng ký định danh với `decryptionTimestamp`, mã hóa cục bộ bằng `eon_key`, sau thời điểm đó lấy khóa qua `/time/get_decryption_key`. Registry chỉ có trên Gnosis (`0x694e5de9345d39C148DA90e6939A3fd2142267D9`) và Chiado (`0x2693a4Fb363AdD4356e6b80Ac5A27fF05FeA6D9F`); endpoint theo thời gian đang chạy, endpoint theo sự kiện "under deployment" — [shutter-api](https://github.com/shutter-network/shutter-api)
- Giới hạn: không có khóa API thì mỗi IP 5 lần đăng ký, 20 lần lấy khóa và 10 lần giải mã mỗi 24 giờ; xin khóa bằng email; khóa bị lỡ do Keyper ngừng sẽ được gửi khi phục hồi; dự án tự nhận phần mềm giai đoạn đầu, có giả định tin cậy ngưỡng, khuyên không dùng cho tài sản giá trị cao; tài liệu không mô tả việc verify khóa hay giải mã on-chain — [shutter-api](https://github.com/shutter-network/shutter-api)
- Snapshot dùng Shutter cho shielded voting từ 2022: phiếu được mã hóa đến khi đề xuất kết thúc; chỉ hoạt động đúng nếu đủ số Keyper trung thực — [Decrypt](https://decrypt.co/105201/snapshot-adds-shielded-voting-daos-help-solve-voter-apathy), [The Block](https://www.theblock.co/post/158084/snapshot-to-let-daos-hide-votes-with-threshold-encryption)
- Một tài liệu thiết kế bỏ phiếu on-chain kiểu Governor dùng Shutter ghi nhận tập Keyper thông đồng có thể kiểm duyệt phiếu nhưng không giả mạo được (qua tóm tắt tìm kiếm, chưa đọc nguyên văn) — [Shutter Governor design (HackMD)](https://hackmd.io/8-eFDp2ITiet8rXtAXCUcw)

**Kleros 2.0**
- `castCommitShutter(_coreDisputeID, _voteIDs, _choiceCommit, _justificationCommit, _identity, _encryptedVote)`: lưu hai cam kết; định danh Shutter và bản mã chỉ phát ra trong event, không lưu, không kiểm tra — [kleros-v2 DisputeKitShutter.sol](https://raw.githubusercontent.com/kleros/kleros-v2/dev/contracts/src/arbitration/dispute-kits/DisputeKitShutter.sol)
- `castVoteShutter(_coreDisputeID, _voteIDs, _choice, _salt, _justification)`: khi tòa bật `hiddenVotes` thì **bất kỳ ai** gọi được, miễn `keccak256(abi.encodePacked(choice, salt))` khớp cam kết và cam kết lý do khớp; riêng juror được reveal không cần kiểm lý do: "The juror is allowed to reveal without verifying the justification commitment for recovery purposes."; hợp đồng không nhận, không verify khóa Shutter và không giải mã gì — [kleros-v2 DisputeKitShutter.sol](https://raw.githubusercontent.com/kleros/kleros-v2/dev/contracts/src/arbitration/dispute-kits/DisputeKitShutter.sol)
- Tiến độ: PoC tháng 4/2025 — [PR #1964](https://github.com/kleros/kleros-v2/pull/1964); tính năng khôi phục cam kết Shutter đã merge (09/2025) — [Kleros dev update 09/2025](https://blog.kleros.io/kleros-development-update-september-2025); sửa lỗi sau meta-audit của Certora cho dispute kit Shutter đã merge đầu tháng 3/2026 — [Kleros dev update 03/2026](https://blog.kleros.io/kleros-development-update-march-2026/)

### Inferences
- Bản chuyển sang Arc không cần Shutter: Judge mã hóa `(vote, salt)` tới round drand R (thời điểm kết thúc commit) bằng `tlock-js` trong trình duyệt, nộp `commit = keccak256(vote, salt)` kèm bản mã trong calldata hoặc event. Sau round R, bất kỳ ai (bên tranh chấp, Judge khác, thành viên pool) lấy chữ ký round R từ relay, giải mã off-chain và gọi `revealFor`. Hợp đồng chỉ so hash, tốn vài chục nghìn gas.
- Điều đạt được: (e) giảm từ "cả 3 Judge phải quay lại" xuống "một người bất kỳ trên đời nộp hộ", và các bên thắng kiện có động cơ sẵn. Nếu drand ngừng, Judge vẫn tự reveal thủ công, tức suy giảm về đúng cơ chế hiện tại chứ không tệ hơn.
- Điều **không** đạt được: Judge có thể đăng bản mã rác rồi tự quyết reveal hay không sau khi thấy phiếu người khác. Hợp đồng không phân biệt được vì không giải mã on-chain; muốn chặn phải verify bản mã on-chain (IBE cần giá trị pairing trong GT, trong khi precompile EVM chỉ có phép kiểm pairing) hoặc bằng chứng zk rằng bản mã đúng dạng. Biện pháp thực dụng: coi bản mã không giải được như không reveal và phạt như cũ; quyền chọn này vẫn tồn tại nhưng có giá bằng khoản stake bị mất.
- Sao chép phiếu: commit có salt đã chặn; mã hóa khóa thời gian không thêm gì ở điểm này. Giá trị của nó nằm ở liveness của reveal và ở việc không ai (kể cả Judge thông đồng) chứng minh được phiếu cho nhau trước giờ mở, trừ khi tự tiết lộ salt.
- Ai phải nộp khóa giải mã: với drand không ai "phải" nộp, vì chữ ký round là dữ liệu công khai lấy từ mọi relay; với Shutter, Keyper phải phát khóa và ứng dụng phụ thuộc API có giới hạn tần suất cùng registry trên Gnosis, nên Shutter không phù hợp cho hợp đồng bất biến trên Arc.
- Kết hợp với mục 6: gộp claim, commit và bản mã tlock trong một giao dịch cho ra quy trình hai pha (nộp, rồi mở tự động) thay cho bốn pha hiện tại (ghi seed, claim, commit, reveal).

### Gaps
- Không tìm được chi phí gas của giải mã khóa thời gian on-chain (blocklock-solidity) hay cách nó kiểm tính đúng của khóa giải mã; mạng dcipher mà nó phụ thuộc có vẻ đã ngừng.
- Chưa xác nhận `tlock-js` hỗ trợ mã hóa tới evmnet (BN254); tài liệu chỉ nêu quicknet. Vì giải mã diễn ra off-chain nên có thể dùng quicknet cho tlock độc lập với beacon dùng cho seed.
- Chưa xác nhận dispute kit Shutter của Kleros đã chạy production trên Arbitrum One hay mới ở môi trường beta ("Neo"); không tìm thấy số Keyper và ngưỡng của Shutter, cũng như ghi nhận sự cố khóa không được phát.
- Chưa có nguồn về kích thước bản mã tlock cho thông điệp ngắn (ảnh hưởng chi phí calldata).
