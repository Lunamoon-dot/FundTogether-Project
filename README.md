# FundTogether

Tài trợ có nghiệm thu: tiền của người tài trợ nằm trong escrow và chỉ được chi theo từng
milestone, sau khi các Judge chọn ngẫu nhiên cho đủ ba phiếu PASS cho bằng chứng và không tòa kháng cáo nào lật lại.

- Luật của hệ thống: [`docs/SPEC.md`](docs/SPEC.md) — tài liệu chuẩn duy nhất.
- Vì sao hệ thống có hình dạng này: [`docs/DECISIONS.md`](docs/DECISIONS.md).
- Kế hoạch nghiên cứu: [`docs/RESEARCH.md`](docs/RESEARCH.md).

## Trạng thái

| Giai đoạn | Nội dung | Trạng thái |
| --- | --- | --- |
| G0 | SPEC (hiện là v1.5) và nhật ký quyết định | Xong |
| G1 | Hai hợp đồng lõi, test theo từng luật, invariant test | Xong |
| G2 | Giao diện web đọc thẳng từ chain, một lệnh khởi động | Xong (chưa bấm thử từng nút trong trình duyệt) |
| G3 | Mô hình giải tích, mô phỏng, đo gas | Xong: [`research/FINDINGS.md`](research/FINDINGS.md) |
| G4 | Thử nghiệm với người thật | Chưa bắt đầu |

### Đường tới bản chạy thật

| Bước | Nội dung | Trạng thái |
| --- | --- | --- |
| P1 | Ví thật trong giao diện, script triển khai lên Arc testnet, đọc dữ liệu không cần quét chain | Mã xong; chưa triển khai, chưa thử với ví thật |
| P2 | Lập tòa bằng vé, không tính trước hay lái được (SPEC v1.1) | Xong ở hợp đồng và giao diện; chưa thử trên Arc |
| P3 | Mức cọc Judge theo giá trị milestone (SPEC v1.1) | Xong |
| P3b | Phí Judge theo % milestone, lý do công khai của Judge, kháng cáo có đặt cược lên tòa thứ hai (SPEC v1.2) | Xong trên chain local |
| P3c | PASS cần ba phiếu PASS (tự lấy thêm 2 Judge khi phiếu lệch), kháng cáo lên tòa 5 Judge, phạt cọc Judge bị lật, lý do khóa từ lúc commit (SPEC v1.3) | Xong ở hợp đồng, giao diện và kịch bản mẫu trên chain local |
| P3d | Hai cách gọi vốn: một lần cho cả campaign, hoặc theo từng milestone (SPEC v1.4); mô hình so sánh `research/funding_model.py` | Xong ở hợp đồng, giao diện và kịch bản mẫu trên chain local |
| P3e | Ghế dự bị cho mỗi tòa (SPEC v1.5); phân tích độ nhạy `research/sensitivity.py` | Xong ở hợp đồng, giao diện và kịch bản mẫu trên chain local |
| P3f | So sánh 130 luật tòa theo ba chi phí (`research/design_space.py`) | Xong; không luật nào hơn v1.5 ở cả ba chi phí |
| P3g | Tiền đặt cọc của creator, tiền cược kháng cáo góp chung (SPEC v1.6); mô hình lãi lỗ của gian lận `research/attack_cost.py` | Xong ở hợp đồng, giao diện và kịch bản mẫu trên chain local |
| P3h | Tòa đầu 3 hoặc 5 ghế do creator chọn, tòa kháng cáo lớn hơn 2 ghế (SPEC v1.7) | Xong ở hợp đồng, giao diện và kịch bản mẫu trên chain local |
| P4 | Giao diện cho người dùng thật: chỉ dẫn từng bước, điện thoại, trang hướng dẫn | Chưa làm |
| P5 | Thử với cộng đồng trên testnet (cũng là G4) | Chưa bắt đầu |
| P6 | Kiểm toán độc lập, rà soát pháp lý | Cần bên ngoài |
| P7 | Mainnet với hạn mức nhỏ | Sau P6 |

## Chạy

Cần Node 20+ và Foundry. Trên Windows, Foundry chạy trong WSL (mặc định distro `Ubuntu-24.04`;
đổi bằng biến môi trường `FT_WSL_DISTRO`).

```bash
git submodule update --init
npm run dev      # Anvil + triển khai hợp đồng + giao diện tại http://localhost:5173
npm run seed     # (terminal khác) nạp ba campaign mẫu ở ba trạng thái
npm test         # forge test
```

### Triển khai lên Arc testnet

```bash
# trong WSL, một lần: tạo keystore cho ví triển khai (ví cần ít USDC testnet từ faucet.circle.com)
cast wallet import ft-deployer --interactive

npm run deploy -- arc-testnet ft-deployer   # triển khai và trỏ giao diện vào bản đó
npm run app                                 # mở giao diện; người dùng ký bằng ví trình duyệt
npm run deploy -- arc-testnet --use         # máy khác: trỏ giao diện vào bản đã triển khai
```

Ở chế độ local, giao diện dùng 10 tài khoản thử nghiệm công khai của Anvil: chọn vai ở góc trên bên phải.
Thanh màu tối cho phép tua thời gian của chain để vượt qua các hạn chót.

## Cấu trúc

```text
docs/        SPEC.md · DECISIONS.md · RESEARCH.md
contracts/   src/CampaignEscrow.sol · src/JudgeCourt.sol · src/MockUSDC.sol
             test/Protocol.t.sol (một test cho mỗi luật) · test/Invariant.t.sol
             script/Deploy.s.sol
app/         React + viem; đọc trạng thái và event thẳng từ chain
             scripts/seed.mjs (kịch bản đầu-cuối, cũng là dữ liệu mẫu)
research/    model.py (công thức đóng) · sim.py (mô phỏng) · run.py · FINDINGS.md
dev/         start.mjs (một lệnh khởi động) · test.mjs
```
