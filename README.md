# FundTogether

Tài trợ có nghiệm thu: tiền của người tài trợ nằm trong escrow và chỉ được chi theo từng
milestone, sau khi một tòa 3 Judge chọn ngẫu nhiên bỏ phiếu PASS cho bằng chứng.

- Luật của hệ thống: [`docs/SPEC.md`](docs/SPEC.md) — tài liệu chuẩn duy nhất.
- Vì sao hệ thống có hình dạng này: [`docs/DECISIONS.md`](docs/DECISIONS.md).
- Kế hoạch nghiên cứu: [`docs/RESEARCH.md`](docs/RESEARCH.md).

## Trạng thái

| Giai đoạn | Nội dung | Trạng thái |
| --- | --- | --- |
| G0 | SPEC v1.0 và nhật ký quyết định | Xong |
| G1 | Hai hợp đồng lõi, test theo từng luật, invariant test | Xong |
| G2 | Giao diện web đọc thẳng từ chain, một lệnh khởi động | Chưa bắt đầu |
| G3 | Mô hình giải tích, mô phỏng, đo gas | Chưa bắt đầu |
| G4 | Thử nghiệm với người thật | Chưa bắt đầu |

## Chạy test

Cần Foundry. Trên Windows, Foundry chạy trong WSL:

```bash
git submodule update --init
cd contracts
forge test
```

## Cấu trúc

```text
docs/        SPEC.md · DECISIONS.md · RESEARCH.md
contracts/   src/CampaignEscrow.sol · src/JudgeCourt.sol · src/MockUSDC.sol
             test/Protocol.t.sol (một test cho mỗi luật) · test/Invariant.t.sol
```
