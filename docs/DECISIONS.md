# Nhật ký quyết định

Một dòng cho mỗi quyết định. Không có trạng thái "chờ duyệt": điều gì chưa có ở đây thì nằm
ngoài phạm vi.

| # | Ngày | Quyết định | Lý do |
| --- | --- | --- | --- |
| 1 | 28/11/2026 | Xây lại từ đầu trong repo này; repo cũ chỉ để tham khảo, commit `9d42637` được gắn tag `legacy-demo-2026-11-10` làm bản dự phòng. | Chỉ khoảng 35% mã cũ phục vụ hệ thống đang chạy; hợp đồng cũ có hai đường treo escrow. |
| 2 | 28/11/2026 | Không lấy Spec V2 (gây quỹ tuần tự, BackerDAO, Court 2, CCPS-1) làm thứ để xây. | Báo cáo readiness của dự án cũ xếp NO-GO; số liệu SIM-01 không ủng hộ; tám quyết định nền chưa chốt. |
| 3 | 28/11/2026 | Lõi v1.0: gọi vốn cả campaign một lần, một tòa 3 Judge, một lần bốc lại, một lần nộp lại. | Cơ chế nhỏ nhất còn giữ được ý tưởng; mọi thứ khác phải thắng nó trong dữ liệu trước khi được xây. |
| 4 | 28/11/2026 | Hai phiếu reveal trùng nhau là đủ để có phán quyết. | Phiếu thứ ba không đổi được kết quả; quy tắc "cả ba phải reveal" làm 48% số vụ thất bại khi mỗi Judge vắng mặt 20%. |
| 5 | 28/11/2026 | Judge nhận phí cố định khi reveal trong tòa có phán quyết; không phạt phiếu thiểu số; không reveal thì mất cọc. | Phạt thiểu số khiến im lặng có lợi hơn nói thật. |
| 6 | 28/11/2026 | Phí tòa trừ vào ngân sách milestone; khi milestone FAIL thì backer chịu phần phí đó. Không bắt creator đặt cọc. | Ít trạng thái nhất. Xem lại ở v1.1 nếu thử nghiệm cho thấy creator nộp ẩu. |
| 7 | 28/11/2026 | Phạm vi sản phẩm là tài trợ có nghiệm thu cho mọi loại công việc; bỏ nghĩa vụ giao PDF; bằng chứng công khai, có kiểu; tiêu chí là checklist khách quan. | Lấy từ đề xuất V2-General. Hợp đồng vốn không phụ thuộc ngành; bằng chứng công khai giúp Judge kiểm được. |
| 8 | 28/11/2026 | v1.0 không có server, database, indexer. Mô tả và bằng chứng là chuỗi JSON trong event, hợp đồng lưu hash. | Bằng chứng công khai thì không cần kho tệp riêng tư; chain local đủ để giao diện đọc trực tiếp. |
| 9 | 28/11/2026 | `settle(campaignId)` là điểm duy nhất chốt vụ xét và áp kết quả vào campaign. | Loại bỏ bước đồng bộ giữa hai hợp đồng, nơi phát sinh cả hai lỗi treo của bản cũ. |
| 10 | 28/11/2026 | Hồ sơ Maintainer, perks, season, pool Judge theo chuyên môn, kháng cáo: ngoài phạm vi v1.0. | Chỉ xét lại sau khi lõi chạy và có số liệu. |
| 11 | 28/11/2026 | Giao diện demo dùng 10 tài khoản thử nghiệm của Anvil, chọn bằng danh sách thả xuống; không cần tiện ích ví. | Một người đóng được mọi vai trên một máy, hợp với phiên thử nghiệm có hướng dẫn. Kết nối ví thật chỉ thêm khi rời chain local. |
| 12 | 29/11/2026 | Mục tiêu mới: sản phẩm chạy thật cho cộng đồng. Lộ trình: testnet công khai → thử với cộng đồng → kiểm toán độc lập → mainnet với hạn mức nhỏ. | Hợp đồng giữ tiền người khác; không bước nào trong lộ trình bỏ qua được. |
| 13 | 29/11/2026 | Pool Judge vẫn mở và dựa trên tiền cọc, không có quản trị viên duyệt Judge. Rủi ro một người dùng nhiều ví được ghi nhận là giới hạn đã biết. | Dự án cũ đã khóa điều này (Spec V2 mục L5, Threat Model T01) và nguyên tắc "không admin" là cốt lõi. Mức cọc so với số tiền của vụ xét phải được ấn định trước mainnet. |
| 14 | 29/11/2026 | Mạng triển khai: Arc (của Circle). Testnet trước (chain 5042002). | Lựa chọn của chủ dự án. USDC là token gốc và có giao diện ERC-20 6 số thập phân tại `0x3600…0000`. |
| 15 | 29/11/2026 | Hợp đồng ghi lại số block chứa mô tả và bằng chứng (`textBlocks`). | RPC công khai của Arc từ chối quét log trên khoảng rộng (đã thử: 10.000 block bị từ chối). Giao diện lấy đúng block cần thiết, vẫn không cần server. |
| 16 | 29/11/2026 | Salt của phiếu kín được suy ra từ chữ ký của ví trên một thông điệp cố định; không lưu gì trong trình duyệt. | Mất dữ liệu trình duyệt không còn làm Judge mất cọc. Ví ký không tất định (một số ví hợp đồng) không làm Judge được. |
| 17 | 29/11/2026 | SPEC v1.1: cọc theo giá trị milestone, `max(sàn, tỉ lệ × ngân sách)`, và phải có trước khi vụ xét mở. | Lấy lại từ bản cũ (Spec V1 mục 5.2, nguyên tắc P07 và P09) mà v1.0 đã bỏ sót. |
| 18 | 29/11/2026 | SPEC v1.1: lập tòa bằng vé. Hạt giống là hash của block mở vụ xét; ba vé nhỏ nhất tự nhận ghế trong hạn. Bỏ pool và hàm `draw`. | Bản cũ yêu cầu chốt danh sách trước khi có số ngẫu nhiên (mục 6.1, 6.3). Cách bốc của v1.0 tính trước được trên Arc vì `prevrandao` = 0. Vé không phụ thuộc thứ tự hay kích thước pool nên không lái được bằng cách vào/ra pool, và không cần giới hạn số người đăng ký như bản cũ. |
| 19 | 29/11/2026 | Gọi vốn theo chu kỳ (từng milestone) để sau. | Quyết định của chủ dự án. Hiện làm được bằng chuỗi campaign một milestone. |
| 20 | 29/11/2026 | Ưu tiên hoàn thiện đầy đủ logic trên chain local; triển khai Arc xếp sau. Chỗ nào bản cũ không có hoặc không hợp lý thì tự nghiên cứu phương án. | Quyết định của chủ dự án. Thay cho nguyên tắc "cơ chế mới đứng ngoài hợp đồng cho tới khi thắng lõi trong dữ liệu" ở quyết định trước. |
| 21 | 29/11/2026 | SPEC v1.2: phí Judge là tỉ lệ ngân sách milestone do creator đóng băng lúc tạo campaign, thay cho một số tiền cố định. | Lấy từ bản cũ (Spec V2 mục 5.3, V2-L8). Phí và mức cọc cùng tăng theo số tiền đang xét. |
| 22 | 29/11/2026 | SPEC v1.2: mỗi lần reveal kèm lý do công khai. | Bản cũ yêu cầu lưu lý do để kiểm toán công khai (L8) nhưng chưa có cách gắn on-chain (O5). Ở đây lý do đi trong event, hợp đồng ghi số block. |
| 23 | 29/11/2026 | SPEC v1.2: kháng cáo có đặt cược lên một tòa thứ hai; creator kháng cáo FAIL, backer kháng cáo PASS. **Không** dùng bỏ phiếu BackerDAO của bản cũ. | Bỏ phiếu theo căn bậc hai số tiền góp (CWQ-1) bị chia ví qua mặt, chính bản cũ ghi nhận (Q10) và để ở trạng thái chờ duyệt. G3 cho thấy phủ quyết của backer vô dụng khi ít người tham gia hoặc creator tự góp bằng ví phụ (phát hiện 5), và kháng cáo chỉ có ích khi có chọn lọc (phát hiện 3). Tiền cược tạo chọn lọc mà không cần đếm phiếu, nên không có gì cho cá voi hay ví phụ khai thác. |
| 24 | 29/11/2026 | Tòa kháng cáo vô hiệu hai lần: giữ phán quyết của tòa đầu, trả lại tiền cược. | Bản cũ để ngỏ (O6). Hoàn tiền toàn bộ ở đây sẽ cho phép phá một phán quyết PASS đúng chỉ bằng cách làm tòa kháng cáo vô hiệu. |

