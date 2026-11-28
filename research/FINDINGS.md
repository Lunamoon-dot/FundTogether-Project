# Kết quả G3: giải tích, mô phỏng, gas

Ngày 28/11/2026. Số liệu đầy đủ ở [`results/TABLES.md`](results/TABLES.md); chạy lại bằng
`cd research && python run.py`. Đây là bậc 1–3 trong [`docs/RESEARCH.md`](../docs/RESEARCH.md).

**Mọi con số dưới đây là hệ quả của giả định, chưa phải đo đạc.** Hai tham số quyết định tất cả
là `p` (một Judge phán đúng với xác suất bao nhiêu) và `q` (một Judge bỏ không reveal với xác
suất bao nhiêu). Chưa ai đo chúng; đó là việc của G4.

## Trả lời câu hỏi nghiên cứu

Thêm kháng cáo **có thể** tăng độ chính xác khoảng 6–11 điểm phần trăm với chi phí thêm khoảng
16–24% số tòa, nhưng chỉ khi bên thua kháng cáo có chọn lọc. Nếu ai thua cũng kháng cáo thì
kháng cáo không thêm gì và chi phí tăng gấp đôi. Phủ quyết của backer không thắng được tòa một
cách ổn định: nó tốt hơn tòa trong điều kiện lý tưởng và gần như vô dụng khi creator tự góp
vốn bằng ví phụ.

Vì vậy chưa có cơ chế nào "thắng B1 trong dữ liệu" theo đúng tiêu chí đã đặt ra. Kháng cáo là
ứng viên duy nhất đáng thử tiếp, và điều cần đo là hành vi kháng cáo.

## Năm phát hiện

### 1. Bốc lại một lần là đáng giá

Với `p = 0,7`: không bốc lại (B0), 13,0% số vụ thất bại vì tòa vô hiệu khi `q = 0,1` và 26,5%
khi `q = 0,2`. Bốc lại một lần (B1) hạ xuống 1,7% và 7,0%, với 1,13 và 1,27 tòa mỗi vụ. Quyết
định giữ một lần bốc lại trong v1.0 đứng vững.

### 2. Tòa 3 Judge chỉ khuếch đại độ chính xác ở mức vừa phải

Judge đúng 70% thì tòa đúng 78,4%; Judge đúng 80% thì tòa đúng 89,6%. Nói cách khác, nếu Judge
chỉ đúng 70% thì cứ năm phán quyết có một phán quyết sai. Chất lượng của hệ thống phụ thuộc
vào chất lượng Judge và vào việc tiêu chí có kiểm được hay không, nhiều hơn là vào cơ chế.

Mô hình này chưa tính quyền nộp lại một lần của creator sau khi bị FAIL, vốn làm giảm hậu quả
của một phán quyết FAIL sai.

### 3. Lợi ích của kháng cáo phụ thuộc hoàn toàn vào ai kháng cáo

Với `p = 0,7`, `q = 0,1`, B1 đúng 78,0%:

| Kháng cáo khi phán sai | Kháng cáo khi phán đúng | A1 đúng | Số tòa mỗi vụ |
| --- | --- | --- | --- |
| 80% | 10% | 89,1% (+11,1 điểm) | 1,40 |
| 80% | 30% | 86,0% (+7,9 điểm) | 1,58 |
| 100% | 100% | 78,0% (+0,0 điểm) | 2,24 |
| 50% | 100% | 70,1% (−7,9 điểm) | 2,13 |

Kháng cáo chỉ có ích khi bên thua biết mình đúng hay sai tốt hơn tòa, và hành động theo đó.
Muốn vậy cần một khoản đặt cược khi kháng cáo, và khoản đó phải đủ lớn để người biết mình sai
không kháng cáo. Mức cược nào đạt được điều đó là câu hỏi mở.

### 4. Sai số tương quan làm tòa kém đi, và mô hình của tôi đánh giá kháng cáo quá lạc quan ở đây

Khi ba Judge sai cùng nhau (ví dụ cùng bị một bằng chứng đánh lừa), tòa mất dần lợi thế số
đông: với `p = 0,7`, B1 giảm từ 77,9% (độc lập) xuống 69,7% (tương quan hoàn toàn).

Trong mô phỏng, lợi ích của kháng cáo lại tăng theo tương quan (từ +11,1 lên +15,3 điểm). Con
số này **không nên tin**: mô phỏng cho tòa kháng cáo một lần rút thăm độc lập với tòa đầu. Nếu
nguyên nhân sai là bằng chứng gây hiểu lầm thì tòa kháng cáo cũng xem đúng bằng chứng đó và
sai theo. Cần mô hình hóa tương quan giữa hai tòa trước khi dùng kết quả này.

### 5. Phủ quyết của backer không có bộ tham số nào chịu được mọi tình huống

Với 20 backer góp đều, backer đánh giá đúng 70%:

| Tình huống | Ngưỡng 30% | Ngưỡng 50% |
| --- | --- | --- |
| 60% tham gia, không ai gian lận: chặn được việc tồi | 90,8% | 30,6% |
| 30% tham gia: chặn được việc tồi | 23,0% | 0,4% |
| 60% tham gia, creator tự góp 40% vốn: chặn được việc tồi | 38,9% | 0,4% |
| 60% tham gia, 20% backer luôn phản đối để lấy lại tiền: việc tốt được trả | 56,0% | 98,0% |

Ngưỡng thấp thì backer đòi tiền lại chặn được việc tốt; ngưỡng cao thì chỉ cần backer thờ ơ
hoặc creator tự góp vốn là việc tồi lọt qua. Tòa không phụ thuộc vào hành vi của backer, và
đó là lý do giữ tòa. Công bằng mà nói: khi 90% backer tham gia và họ đánh giá đúng 80%, phủ
quyết đạt 99,4%, cao hơn mọi cấu hình tòa trong bảng.

## Rủi ro lớn nhất không nằm ở cơ chế bỏ phiếu

Một bên kiểm soát 2 trong 5 ví của pool chiếm được tòa với xác suất 30%; kiểm soát một phần ba
pool thì khoảng 23–25% dù pool lớn cỡ nào. Chi phí duy nhất để thêm một ví vào pool là 20 mUSDC
tiền cọc. **Với pool mở như v1.0, giao thức không an toàn cho tiền thật**, bất kể có kháng cáo
hay không. Ai được vào pool là câu hỏi thiết kế quan trọng hơn kháng cáo.

## Gas (bậc 3)

Đo bằng `forge test --gas-report` trên hợp đồng v1.0, lấy trung vị:

| Bước | Gas |
| --- | --- |
| `createCampaign` | 255.000 |
| `contribute` | 92.000 |
| `submitEvidence` (mở vụ xét) | 205.000 |
| `draw` | 237.000 |
| `commit` × 3 | 168.000 |
| `reveal` × 3 | 136.000 |
| `settle` (chốt và trả tiền) | 326.000 |
| **Một milestone, từ nộp bằng chứng đến trả tiền** | **khoảng 1.070.000, trong 9 giao dịch** |

Một tầng kháng cáo sẽ lặp lại gần trọn chuỗi `draw` → `settle`, tức thêm khoảng 0,9 triệu gas
cho mỗi vụ bị kháng cáo. Tôi chưa quy đổi ra tiền vì chưa chọn chain triển khai.

## Giới hạn

- Judge được coi là giống hệt nhau và không học hỏi qua các vụ.
- Không mô hình hóa hối lộ, thông đồng giữa các Judge, hay việc Judge bỏ phiếu theo số đông
  thay vì tự đánh giá.
- Phần phủ quyết giả định backer góp đều; vốn tập trung vào vài ví sẽ cho kết quả khác.
- Bảng 2 dùng mô phỏng 40.000 lượt mỗi ô (khoảng tin cậy 95% rộng cỡ ±0,4 điểm); các bảng còn
  lại là công thức đóng. Mô phỏng tái hiện công thức đóng trong sai số ±1,2 điểm
  (`test_model.py`, 8 test).

## Việc G4 cần đo

1. `p`: tỉ lệ Judge phán đúng trên các milestone mẫu đã biết đáp án.
2. `q`: tỉ lệ Judge không reveal.
3. Mức độ các Judge sai cùng nhau trên cùng một bằng chứng.
4. Khi thua, người biết mình sai có kháng cáo không, ở các mức cược khác nhau.
