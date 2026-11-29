// Bộ vụ xét có đáp án biết trước cho thử nghiệm trong nhóm. Đáp án nằm ở answers.json và
// không được nạp vào trang chấm. Mọi dự án, đường dẫn và số liệu dưới đây là hư cấu; bằng
// chứng được chép nguyên văn vào đây để người chấm không phải mở trang ngoài.
window.CASES = [
  {
    id: 'c01', title: 'Thư viện tách từ tiếng Việt — bản 1.0',
    criteria: ['Có tag v1.0.0 trên repo', 'CI của đúng commit mang tag v1.0.0 báo xanh', 'CHANGELOG có mục v1.0.0'],
    evidence: 'Tag: v1.0.0 → commit 4f2a9c1 (12/01).\nCI: commit 4f2a9c1 — 212 test, 212 đạt, trạng thái: passed.\nCHANGELOG.md:\n## v1.0.0 (12/01)\n- Bản ổn định đầu tiên\n- Hỗ trợ từ ghép',
  },
  {
    id: 'c02', title: 'Bộ icon mã nguồn mở — đợt 1',
    criteria: ['Có ít nhất 120 icon định dạng SVG', 'Có trang xem trước công khai', 'Giấy phép MIT nằm trong repo'],
    evidence: 'Thư mục /svg: 96 tệp .svg.\nTrang xem trước: icons.example/preview (mở được, hiển thị 96 icon).\nTệp LICENSE: MIT License, Copyright (c) 2026.',
  },
  {
    id: 'c03', title: 'Khóa học Solidity — phần 1',
    criteria: ['Có 6 video công khai', 'Mỗi video có bài tập kèm lời giải trong repo'],
    evidence: 'Danh sách phát: 6 video, tất cả ở chế độ Công khai (bài 1 đến bài 6).\nRepo /bai-tap: bai-1/ đến bai-6/, mỗi thư mục có de-bai.md và loi-giai.md.',
  },
  {
    id: 'c04', title: 'Báo cáo khảo sát thói quen đọc sách',
    criteria: ['Báo cáo PDF công khai, ít nhất 20 trang', 'Dữ liệu thô (đã ẩn danh) công khai ở dạng CSV', 'Cỡ mẫu ít nhất 300 người'],
    evidence: 'bao-cao.pdf: 27 trang.\ndu-lieu.csv: 1 dòng tiêu đề + 318 dòng dữ liệu; không có cột họ tên, email hay số điện thoại.\nTrang 3 của báo cáo: "Cỡ mẫu: n = 318".',
  },
  {
    id: 'c05', title: 'Ứng dụng tra cứu xe buýt — bản thử',
    criteria: ['Có tệp cài đặt Android (.apk) tải được', 'Ứng dụng tra được ít nhất 30 tuyến', 'Có video quay màn hình thao tác tra một tuyến'],
    evidence: 'Trang phát hành: busapp-0.9.apk (18 MB), tải được.\nMàn hình danh sách tuyến trong video: hiển thị "Tất cả (12 tuyến)".\nVideo: 2 phút 10 giây, tra tuyến số 01 từ đầu đến cuối.',
  },
  {
    id: 'c06', title: 'Dịch tài liệu hướng dẫn sang tiếng Việt',
    criteria: ['Dịch đủ 14 chương của bản gốc', 'Bản dịch được xuất bản tại một địa chỉ công khai', 'Có bảng thuật ngữ'],
    evidence: 'Trang docs-vi.example: mục lục gồm chương 1 đến chương 14, mở từng chương đều có nội dung tiếng Việt.\nTrang /thuat-ngu: bảng 86 thuật ngữ Anh–Việt.',
  },
  {
    id: 'c07', title: 'Bộ dữ liệu ảnh biển báo giao thông',
    criteria: ['Ít nhất 5.000 ảnh có nhãn', 'Có tệp mô tả cấu trúc dữ liệu (README)', 'Giấy phép cho phép dùng lại cho nghiên cứu'],
    evidence: 'Tệp nén: 5.412 ảnh; labels.csv có 5.412 dòng nhãn.\nREADME.md: mô tả thư mục, 43 lớp nhãn, cách chia train/test.\nLICENSE: "All rights reserved. Không được sao chép hay sử dụng khi chưa có văn bản đồng ý."',
  },
  {
    id: 'c08', title: 'Plugin kiểm tra chính tả cho trình soạn thảo',
    criteria: ['Plugin có trên kho plugin chính thức', 'Phiên bản phát hành là 2.0 trở lên', 'Có ít nhất 3 ảnh chụp màn hình trong trang mô tả'],
    evidence: 'Kho plugin chính thức: "Chính tả Việt" — phiên bản 2.1.0, cập nhật 03/02.\nTrang mô tả: 4 ảnh chụp màn hình.',
  },
  {
    id: 'c09', title: 'Podcast lịch sử địa phương — mùa 1',
    criteria: ['Phát hành 8 tập', 'Mỗi tập dài ít nhất 20 phút', 'Có bản ghi chữ (transcript) cho từng tập'],
    evidence: 'Nguồn RSS: 8 tập. Thời lượng: 24:10, 31:02, 22:45, 20:30, 27:18, 25:00, 33:41, 21:07.\nThư mục /transcript: tap-1.md … tap-8.md, tệp nào cũng có nội dung.',
  },
  {
    id: 'c10', title: 'Công cụ chuyển đổi bảng mã cũ sang Unicode',
    criteria: ['Hỗ trợ TCVN3 và VNI', 'Có bộ test tự động và tất cả test đạt', 'Có hướng dẫn sử dụng bằng tiếng Việt'],
    evidence: 'README (tiếng Việt): cách cài, cách dùng, ví dụ cho TCVN3 và VNI.\nKết quả chạy test trên CI: 58 test — 55 passed, 3 failed (test_vni_dau_hoi, test_vni_dau_nga, test_vni_chu_hoa).',
  },
  {
    id: 'c11', title: 'Thư viện biểu đồ — bản 2.3',
    criteria: ['Có tag v2.3.0', 'CI của đúng commit mang tag v2.3.0 báo xanh', 'Gói v2.3.0 có trên kho gói'],
    evidence: 'Tag: v2.3.0 → commit a81c0de.\nCI: nhánh main, commit b7733f2 (commit kế sau a81c0de) — passed. Commit a81c0de — failed (2 test lỗi).\nKho gói: charts 2.3.0, phát hành 09/02.',
  },
  {
    id: 'c12', title: 'Sách ảnh về làng nghề — bản điện tử',
    criteria: ['PDF ít nhất 60 trang', 'Có ít nhất 40 ảnh do nhóm tự chụp', 'Phát hành miễn phí tại địa chỉ công khai'],
    evidence: 'lang-nghe.pdf: 64 trang, tải miễn phí tại sach.example/lang-nghe.\nTrang cuối, mục "Nguồn ảnh": 46 ảnh — ảnh 1–41 "Nhóm tác giả", ảnh 42–46 "Ảnh tư liệu của bảo tàng".',
  },
  {
    id: 'c13', title: 'API thời tiết mở — giai đoạn 1',
    criteria: ['API công khai trả dữ liệu cho ít nhất 63 tỉnh thành', 'Có tài liệu mô tả các endpoint', 'Thời gian hoạt động trong 30 ngày gần nhất từ 99% trở lên'],
    evidence: 'GET /v1/provinces trả về mảng 63 phần tử.\nTrang /docs: mô tả 5 endpoint, có ví dụ.\nTrang trạng thái (bên thứ ba theo dõi): "30 ngày: 97,8% uptime".',
  },
  {
    id: 'c14', title: 'Bộ đề luyện thi tin học — đợt 2',
    criteria: ['Có 50 bài tập mới', 'Mỗi bài có bộ test chấm tự động', 'Có lời giải mẫu cho ít nhất 25 bài'],
    evidence: 'Thư mục /dot-2: 50 thư mục bài (b051 … b100), mỗi thư mục có de.md và tests/ (10 tệp vào/ra).\nThư mục /loi-giai: 25 tệp, từ b051.cpp đến b075.cpp.',
  },
  {
    id: 'c15', title: 'Phần mềm quản lý thư viện trường — bản 1.0',
    criteria: ['Có bản cài đặt cho Windows', 'Có hướng dẫn cài đặt', 'Đã triển khai thử tại ít nhất 2 trường, có xác nhận bằng văn bản'],
    evidence: 'Trang phát hành: setup-1.0.exe.\nHUONG-DAN.pdf: 12 trang.\nThư mục /xac-nhan: 1 tệp — "Giấy xác nhận triển khai thử — Trường THCS A", có chữ ký và dấu. Ghi chú của creator: "Trường thứ hai đã dùng nhưng chưa kịp ký giấy."',
  },
  {
    id: 'c16', title: 'Mô hình nhận dạng giọng nói tiếng Việt',
    criteria: ['Công bố trọng số mô hình', 'Tỉ lệ lỗi từ (WER) trên tập kiểm tra đã nêu dưới 12%', 'Có script tái lập kết quả đánh giá'],
    evidence: 'Trang mô hình: model.bin (310 MB), tải được.\neval.sh có trong repo.\nKết quả do creator công bố: "WER trên tập kiểm tra VIVOS-test: 11,4%". Nhật ký chạy eval.sh đính kèm: "dataset=VIVOS-test … WER=11.4".',
  },
  {
    id: 'c17', title: 'Trang web bản đồ điểm thu gom rác tái chế',
    criteria: ['Trang web công khai', 'Có ít nhất 200 điểm trên bản đồ', 'Mỗi điểm có địa chỉ và giờ mở cửa'],
    evidence: 'taiche.example mở được.\nBộ đếm trên trang: "214 điểm".\nTệp dữ liệu points.json: 214 phần tử; trường "address" có ở 214 phần tử; trường "hours" có ở 151 phần tử, 63 phần tử còn lại là chuỗi rỗng.',
  },
  {
    id: 'c18', title: 'Bộ font chữ thư pháp — 2 kiểu',
    criteria: ['Hai tệp font (.otf) tải được', 'Mỗi font đủ bộ dấu tiếng Việt', 'Giấy phép OFL'],
    evidence: 'Tải được: ThuPhap-Regular.otf, ThuPhap-Bold.otf.\nẢnh kiểm tra của creator cho cả hai font: bảng 134 ký tự có dấu tiếng Việt, không ô nào trống.\nOFL.txt: SIL Open Font License 1.1.',
  },
  {
    id: 'c19', title: 'Nghiên cứu chất lượng nước giếng — báo cáo giữa kỳ',
    criteria: ['Lấy mẫu tại ít nhất 40 giếng', 'Mỗi mẫu có kết quả của phòng thí nghiệm được công nhận', 'Báo cáo giữa kỳ công khai'],
    evidence: 'Báo cáo giữa kỳ (PDF công khai), bảng 2: 42 giếng.\nPhụ lục: 42 phiếu kết quả. 30 phiếu của "Trung tâm phân tích X (VILAS 123)". 12 phiếu ghi "Đo bằng bộ thử nhanh tại hiện trường — nhóm nghiên cứu".',
  },
  {
    id: 'c20', title: 'Trò chơi giáo dục học bảng cửu chương',
    criteria: ['Chơi được trên trình duyệt tại địa chỉ công khai', 'Có 9 màn tương ứng bảng 2 đến bảng 10', 'Mã nguồn công khai'],
    evidence: 'cuuchuong.example mở được, chơi được.\nMàn hình chọn màn: Bảng 2, Bảng 3, Bảng 4, Bảng 5, Bảng 6, Bảng 7, Bảng 8, Bảng 9, Bảng 10.\nRepo công khai, commit gần nhất 3 ngày trước.',
  },
  {
    id: 'c21', title: 'Thư viện tách từ — bản 1.1 (nộp lại)',
    criteria: ['Tốc độ xử lý tăng ít nhất 30% so với bản 1.0 trên bộ đo đã nêu', 'Kết quả đo tái lập được bằng script trong repo', 'Không test nào của bản 1.0 bị hỏng'],
    evidence: 'benchmark/REPORT.md: bản 1.0 — 41.200 từ/giây; bản 1.1 — 52.300 từ/giây (cùng máy, cùng bộ đo).\nbenchmark/run.sh có trong repo.\nCI bản 1.1: 230 test, 230 đạt (gồm 212 test của bản 1.0).',
  },
  {
    id: 'c22', title: 'Video hướng dẫn sơ cứu — 10 tình huống',
    criteria: ['Có 10 video công khai', 'Mỗi video có phụ đề tiếng Việt', 'Nội dung được một bác sĩ rà soát, có tên và nơi công tác'],
    evidence: 'Danh sách phát: 10 video. 9 video Công khai; video "Tình huống 7" ở chế độ Không công khai (chỉ ai có đường dẫn mới xem được).\nCả 10 video có phụ đề tiếng Việt.\nCuối mỗi video: "Rà soát chuyên môn: BS. Nguyễn Văn B, Bệnh viện C".',
  },
  {
    id: 'c23', title: 'Ứng dụng ghi chi tiêu — bản 1.0',
    criteria: ['Có trên cửa hàng ứng dụng Android', 'Có tính năng xuất dữ liệu ra CSV', 'Chính sách quyền riêng tư công khai'],
    evidence: 'Cửa hàng ứng dụng: "Sổ Chi Tiêu" 1.0.2, cài được.\nGhi chú phát hành 1.0.2: "Thêm xuất dữ liệu ra CSV (Cài đặt → Xuất)". Ảnh chụp màn hình thứ 5 cho thấy nút "Xuất CSV".\nsochitieu.example/quyen-rieng-tu mở được.',
  },
  {
    id: 'c24', title: 'Tài liệu tập huấn an toàn mạng cho giáo viên',
    criteria: ['Bộ slide ít nhất 40 trang', 'Có bài kiểm tra 20 câu kèm đáp án', 'Đã tập huấn thử cho ít nhất 30 giáo viên, có danh sách điểm danh'],
    evidence: 'slide.pdf: 44 trang.\nkiem-tra.pdf: 20 câu; dap-an.pdf: 20 đáp án.\ndiem-danh.pdf: danh sách có chữ ký, đánh số từ 1 đến 28.',
  },
  {
    id: 'c25', title: 'Công cụ dòng lệnh sao lưu ảnh',
    criteria: ['Chạy được trên Windows, macOS và Linux', 'Có bản phát hành v1.0.0 kèm tệp nhị phân cho từng hệ', 'Có tài liệu các lệnh'],
    evidence: 'Trang phát hành v1.0.0: backup-windows-x64.zip, backup-linux-x64.tar.gz.\nREADME: "macOS: tự biên dịch từ mã nguồn bằng `make`."\nTrang docs: mô tả 7 lệnh.',
  },
  {
    id: 'c26', title: 'Bản đồ số di tích trong tỉnh',
    criteria: ['Có ít nhất 150 di tích', 'Mỗi di tích có tọa độ và ít nhất một ảnh', 'Dữ liệu tải được ở định dạng mở (GeoJSON)'],
    evidence: 'ditich.geojson (tải được): 163 đối tượng; đối tượng nào cũng có tọa độ.\nTrường "photos": 163 trên 163 đối tượng có ít nhất 1 đường dẫn ảnh; thử ngẫu nhiên 10 đường dẫn, cả 10 mở được.',
  },
  {
    id: 'c27', title: 'Hệ thống chấm bài tự động — giai đoạn 2',
    criteria: ['Hỗ trợ ít nhất 4 ngôn ngữ lập trình', 'Chạy bài nộp trong môi trường cách ly', 'Có báo cáo kiểm thử tải với ít nhất 100 bài nộp đồng thời'],
    evidence: 'Trang nộp bài: chọn được C++, Python, Java, Pascal.\nTài liệu kiến trúc: "Mỗi bài nộp chạy trong một container riêng, không có mạng".\nload-test.md: "Kịch bản: 100 bài nộp đồng thời. Kết quả: 100/100 chấm xong, trung vị 3,2 giây".',
  },
  {
    id: 'c28', title: 'Tuyển tập truyện ngắn thiếu nhi — bản in thử',
    criteria: ['Có 12 truyện', 'Mỗi truyện có ít nhất một tranh minh họa', 'Bản PDF dàn trang hoàn chỉnh công khai'],
    evidence: 'tuyen-tap.pdf (công khai), mục lục: 12 truyện.\nLật từng truyện: truyện 1–9 và 11–12 có tranh; truyện 10 ("Con diều giấy") có một khung trống ghi "tranh sẽ bổ sung".',
  },
  {
    id: 'c29', title: 'Bộ công cụ kiểm tra khả năng tiếp cận của trang web',
    criteria: ['Kiểm tra được ít nhất 20 quy tắc', 'Có tiện ích mở rộng cho trình duyệt trên kho chính thức', 'Kết quả xuất được ra tệp'],
    evidence: 'Tài liệu /rules: liệt kê 23 quy tắc, mỗi quy tắc có ví dụ đạt và không đạt.\nKho tiện ích chính thức: "A11y Việt" 1.2, cài được.\nẢnh chụp màn hình: nút "Xuất JSON" và một tệp report.json mẫu.',
  },
  {
    id: 'c30', title: 'Nghiên cứu năng suất lúa — thu thập số liệu vụ 1',
    criteria: ['Số liệu của ít nhất 60 hộ', 'Mỗi hộ có diện tích, giống lúa và sản lượng', 'Dữ liệu công khai kèm mô tả phương pháp'],
    evidence: 'vu-1.csv (công khai): 64 dòng dữ liệu, các cột: ma_ho, dien_tich, giong, san_luong. Không ô nào trống.\nphuong-phap.md: cách chọn hộ, cách đo sản lượng.\nKiểm tra trùng lặp: cột ma_ho có 64 dòng nhưng chỉ 52 giá trị khác nhau; 12 dòng trùng hoàn toàn với dòng khác.',
  },
]
