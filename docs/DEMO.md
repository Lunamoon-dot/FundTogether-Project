# Kịch bản demo (khoảng 7 phút)

Dùng cho buổi thuyết trình. Chạy hoàn toàn trên máy cá nhân, không cần mạng, không cần ví.

## Chuẩn bị (trước khi vào phòng)

1. Mở terminal ở thư mục dự án, chạy `npm run dev` và đợi tới khi hiện dòng
   `Local: http://localhost:5173/`. Bước `[2/3]` mất 2–3 phút; chạy `npm run seed` trước khi
   nó xong sẽ báo lỗi và phải làm lại từ đầu.
2. Ở terminal thứ hai, chạy `npm run seed`. Lệnh in ra 4 campaign mẫu và danh sách Judge của
   tòa đang mở; ghi lại ba Judge đầu (ghế chính).
3. Mở `http://localhost:5173`. Để sẵn terminal thứ hai cho bước 6.

Nếu phải làm lại từ đầu: dừng `npm run dev` (Ctrl+C), chạy lại hai lệnh trên. Mỗi lần chạy là
một chain mới, dữ liệu cũ không còn.

## Trình bày

| Phút | Màn hình | Thao tác | Nói gì |
| --- | --- | --- | --- |
| 0–1 | Trang danh sách campaign | Không bấm gì | Bài toán: tiền đi trước kết quả. Ở đây tiền nằm trong hợp đồng, chỉ ra theo từng milestone. Thanh trên cùng: chọn vai (creator, backer, Judge) và tua thời gian của chain. |
| 1–2 | Campaign #2 (đang gọi vốn) | Chọn vai Backer A, góp một số tiền | Góp chưa đủ mục tiêu thì chưa ai được gì; hết hạn không đủ thì hoàn 100%. |
| 2–3,5 | Campaign #4 (đang chờ tòa) | Chọn một Judge ghế chính, mở tab Judge, ghi lý do, commit PASS; lặp lại với hai Judge còn lại; bấm "+1 ngày" để mở reveal; reveal cả ba; bấm "Chốt" | Judge được bốc thăm bằng vé, bỏ phiếu kín kèm lý do. Lý do khóa từ lúc commit. Ba phiếu PASS: milestone được PASS tạm thời, chờ hạn kháng cáo. |
| 3,5–5 | Campaign #1 (đã hoàn tiền) | Cuộn qua lịch sử milestone | Một vụ đầy đủ: FAIL lần đầu, nộp lại, PASS 2–1 nên tự lấy thêm 2 Judge, hai người cùng góp tiền cược để kháng cáo, tòa 5 Judge lật lại 4–1, Judge bỏ phiếu PASS bị phạt, hai người kháng cáo chia thưởng, creator mất tiền đặt cọc 10% và backer nhận lại nhiều hơn số đã góp (321 trên 300). |
| 5–6 | Campaign #3 (gọi vốn theo milestone) | Chỉ vào vòng góp cho milestone 2 và tòa #5 | Cách gọi vốn thứ hai: mỗi milestone một vòng góp. Ở tòa #5 một ghế chính vắng mặt và mất cọc; phiếu của Judge dự bị được tính thay. |
| 6–7 | Terminal | Chạy `python research/sensitivity.py` | Kết luận không dựa vào một bộ số: quét 288 điểm tham số, dòng nào "holds everywhere" là kết luận đứng vững, dòng "FAILS" là giới hạn đã ghi trong báo cáo. |

## Câu hỏi hội đồng hay gặp

- **Một người lập nhiều ví để chiếm tòa thì sao?** Không cản được hoàn toàn, và tài liệu đã
  công bố cho thấy không cơ chế thuần tiền cọc nào cản được. Cơ chế làm việc đó tốn tiền theo
  giá trị milestone (cọc 5% mỗi ghế), giữ cọc tới hết hạn kháng cáo, và phạt khi bị lật.
- **Creator cứ nộp bừa để cầu may thì sao?** Trước đây việc đó không tốn gì và lãi kỳ vọng
  8,3% ngân sách. Nay bản nộp đầu của mỗi milestone kèm tiền đặt cọc 10%, mất khi milestone
  kết thúc bằng FAIL; mô hình cho mức hòa vốn là 9,0%.
- **Sao không soát lại mọi phán quyết PASS cho chắc?** Đã tính: chỉ đáng tiền khi hơn nửa số
  bản nộp là việc tồi. Kháng cáo có đặt cược chỉ tốn tiền khi có người nghi ngờ.
- **Judge không chuyên môn chấm sao được?** Tiêu chí phải viết ở dạng kiểm được bằng cách mở
  đường dẫn. Mô hình tính với Judge chỉ đúng 67–89%.
- **Sao không để người góp tiền bỏ phiếu?** Người nhiều tiền, hoặc creator tự góp bằng ví phụ,
  sẽ quyết định. Tiền cược kháng cáo cho người tài trợ tiếng nói mà không cần đếm phiếu.
- **Khác gì Kleros?** Từng mảnh đã có ở các hệ tòa phi tập trung. Phần của đề tài là tổ hợp
  cho gây quỹ theo milestone và các luật bất đối xứng theo hậu quả, cùng kết quả so sánh.
- **Đã chạy với tiền thật chưa?** Chưa. Mới chạy trên chain local; cần kiểm toán độc lập trước.
