# Kế hoạch nghiên cứu

## Câu hỏi

Trong tài trợ giải ngân theo milestone, thêm một tầng kháng cáo vào tòa 3 Judge cải thiện độ
chính xác của phán quyết được bao nhiêu, với chi phí và độ trễ nào — và nó có thắng được
phương án đơn giản nhất là để người tài trợ phủ quyết không?

## Các cơ chế được so sánh

| Mã | Cơ chế | Nơi tồn tại |
| --- | --- | --- |
| B1 | Một tòa 3 Judge, bốc lại một lần khi vô hiệu | Hợp đồng v1.0 (`docs/SPEC.md`) |
| B0 | Như B1 nhưng không bốc lại | Mô phỏng |
| A1 | B1 cộng một tầng kháng cáo | Mô phỏng |
| V | Giải ngân lạc quan: tự động trả sau thời gian chờ, trừ khi người tài trợ nắm đủ X% vốn phản đối | Mô phỏng |

Một cơ chế chỉ được viết thành Solidity sau khi thắng B1 trong dữ liệu.

## Bốn bậc bằng chứng

1. **Giải tích.** Công thức đóng cho trường hợp Judge độc lập. Ví dụ: mỗi Judge đúng với xác
   suất `p` thì tòa 3 Judge đúng với xác suất `3p² − 2p³`; một bên kiểm soát tỉ lệ `f` của pool
   chiếm được tòa với xác suất `3f² − 2f³`.
2. **Mô phỏng.** Chỉ cho những gì giải tích không xử lý được: sai số tương quan giữa các Judge,
   vắng mặt, thông đồng, người tài trợ bỏ phiếu chiến lược. Mô phỏng phải tái hiện được đáp số
   ở bậc 1 trước khi kết quả của nó được dùng.
3. **Đo trên hợp đồng.** Gas và số giao dịch của từng luồng, đo trên hợp đồng v1.0.
4. **Thử với người thật.** 15–30 người đóng vai Judge trên bản demo, xét các milestone mẫu đã
   biết đáp án. Thu: tỉ lệ phán đúng, tỉ lệ không reveal, thời gian. Số liệu này thay cho các
   giả định ở bậc 2.

## Quy ước

Hạt giống cố định; cấu hình và kết quả thô được lưu cùng mã; mọi tỉ lệ đi kèm khoảng tin cậy;
kết quả âm cũng được báo cáo.
