# Gây quỹ theo milestone có nghiệm thu phi tập trung

Bản nháp báo cáo đề tài nghiên cứu khoa học cấp trường. Trạng thái: 30/11/2026.
Những chỗ ghi **[CẦN BỔ SUNG]** là phần nhóm phải điền; mọi con số khác lấy từ mã và mô hình
trong repo và tái lập được bằng lệnh ghi ở mục 9.

## Tóm tắt

Gây quỹ cộng đồng trả tiền trước khi có kết quả, nên người tài trợ chịu toàn bộ rủi ro dự án
không được thực hiện. Đề tài xây dựng và đánh giá một cơ chế trong đó tiền nằm trong hợp đồng
thông minh và chỉ được chi theo từng milestone, sau khi một tòa gồm các Judge bốc thăm ngẫu
nhiên xác nhận milestone đạt tiêu chí đã công bố. Không có quản trị viên, máy chủ hay bên trung
gian nào giữ tiền hoặc chọn Judge.

Đề tài trả lời ba câu hỏi bằng mô hình xác suất chính xác và bằng hợp đồng chạy được:

1. Luật tòa nào giảm được tỉ lệ chi tiền cho việc không đạt khi người tài trợ thụ động?
2. Gọi vốn một lần cho cả dự án và gọi vốn theo từng milestone khác nhau ở hạng mục nào?
3. Nộp việc không đạt có lãi không, và cơ chế lấy được gì của người gian lận?

Kết quả chính (Judge đúng 80%, vắng 10%, không ai kháng cáo): luật cho creator kháng cáo làm
tỉ lệ việc không đạt vẫn được trả tăng từ 17,9% lên 32,4%; luật "PASS cần ba phiếu" đưa nó về
7,0%, và về 0,4% khi có người kháng cáo. Ghế dự bị giảm tỉ lệ việc đạt bị từ chối từ 19,8%
xuống 2,9% khi 31% Judge vắng mặt. Gọi vốn theo milestone giảm vốn bị khóa 2,5 lần ở dự án
4 milestone, nhưng chỉ có lợi cho creator khi trên 93% các vòng góp sau đủ vốn. So với 129
luật tòa khác trong cùng họ, không luật nào hơn bộ luật đã chọn ở cả ba chi phí. Nộp việc
không đạt từng không tốn gì và lãi kỳ vọng 8,3% ngân sách; tiền đặt cọc 10% của creator làm
việc đó lỗ ở điểm chuẩn, nhưng không chặn được người vừa là creator vừa giữ nhiều ví Judge.

## 1. Đặt vấn đề

Trên các nền tảng gây quỹ cộng đồng, khoảng 9% dự án đã nhận đủ tiền không giao được gì cho
người ủng hộ **[CẦN BỔ SUNG: nguồn — con số chưa được kiểm chứng, được cho là từ một nghiên cứu về
Kickstarter năm 2015; nhóm cần tra lại và dẫn nguồn trước khi nộp]**. Người ủng hộ không có công cụ nào ngoài lòng tin: tiền đã chuyển đi trước khi
công việc bắt đầu.

Chia tiền theo milestone là cách khắc phục quen thuộc, nhưng nó cần một người quyết định
milestone đã đạt hay chưa. Nếu người đó là nền tảng, ta quay lại bài toán tin một bên trung
gian. Nếu là chính người tài trợ bỏ phiếu, người có nhiều tiền (hoặc creator dùng ví phụ tự
góp) quyết định kết quả.

Đề tài chọn hướng thứ ba: một tòa nhỏ gồm những người ngoài cuộc, được chọn ngẫu nhiên, có
đặt cọc, bỏ phiếu kín.

## 2. Mục tiêu và phạm vi

- Thiết kế bộ luật đầy đủ cho vòng đời một campaign: gọi vốn, nộp bằng chứng, xét duyệt,
  kháng cáo, chi tiền, hoàn tiền.
- Cài đặt bộ luật thành hợp đồng thông minh và một giao diện web đọc trực tiếp từ chain.
- Đánh giá bộ luật bằng mô hình xác suất, so sánh các phương án thay thế.
- Nêu rõ những gì cơ chế không giải quyết được.

Ngoài phạm vi: triển khai với tiền thật, kiểm toán bảo mật độc lập, đánh giá pháp lý.

## 3. Cơ chế

Tài liệu chuẩn là `docs/SPEC.md` (bản 1.7). Tóm tắt:

**Campaign.** Creator đóng băng ngay từ đầu: mục tiêu, danh sách milestone, ngân sách và tiêu
chí nghiệm thu của từng milestone, tỉ lệ phí trả cho Judge. Không ai sửa được sau đó.

**Hai cách gọi vốn.** Một lần: cả mục tiêu phải đủ trước khi công việc bắt đầu. Theo
milestone: mỗi milestone có vòng góp riêng, chỉ mở sau khi milestone trước được nghiệm thu.

**Tòa.** Khi creator nộp bằng chứng, hợp đồng mở một vụ xét. Mỗi ví đã đặt cọc có một vé
`keccak256(hạt giống, địa chỉ)`, với hạt giống là hash của block mở vụ xét. Ba vé nhỏ nhất là
tòa, hai vé kế tiếp là dự bị. Judge bỏ phiếu theo commit–reveal kèm lý do; lý do được khóa từ
lúc commit nên không chép được của người khác.

**Luật bất đối xứng.** Chi tiền sai (PASS cho việc không đạt) không sửa lại được, còn từ chối
sai thì creator nộp lại được. Vì vậy:

- FAIL chỉ cần 2 phiếu và có hiệu lực ngay; creator được nộp lại một lần.
- PASS cần 3 phiếu PASS. Nếu tòa đầu chỉ có 2, hợp đồng tự lấy thêm 2 Judge.
- Creator có thể chọn tòa đầu 5 Judge cho campaign của mình: PASS khi đó cần 5 phiếu PASS và
  tòa kháng cáo có 7 Judge.
- Chỉ PASS bị kháng cáo. Ai cũng kháng cáo được, bằng tiền cược, lên một tòa 5 Judge mới.
  Nhiều người có thể cùng góp tiền cược và chia kết quả theo tỉ lệ.
- Chỉ Judge bỏ phiếu PASS bị giữ cọc, và bị phạt khi tòa kháng cáo lật lại. Một nửa tiền
  phạt thưởng cho người kháng cáo.

**Tiền đặt cọc của creator.** Bản nộp đầu của mỗi milestone kèm tiền đặt cọc 10% ngân sách
milestone đó. Creator nhận lại khi milestone được nghiệm thu; nếu milestone kết thúc bằng FAIL,
khoản này chia cho người đã góp.

**Tiền.** Mọi khoản chi do người nhận tự rút. Một hàm duy nhất `settle` mà ai cũng gọi được
đưa campaign sang bước kế tiếp, nên không campaign nào treo vì thiếu một người có quyền.

## 4. Phương pháp

| Phương pháp | Dùng để | Nằm ở |
| --- | --- | --- |
| Mô hình xác suất chính xác (không lấy mẫu) | So sánh các bộ luật tòa và hai cách gọi vốn | `research/appeal_model.py`, `research/funding_model.py` |
| Phân tích độ nhạy trên 288 điểm tham số | Kiểm tra kết luận có đứng vững khi giả định đổi | `research/sensitivity.py` |
| So sánh một họ 130 luật tòa theo ba chi phí | Kiểm tra bộ luật đã chọn có bị luật khác đánh bại không | `research/design_space.py` |
| Mô hình lãi lỗ của người gian lận | Xác định cơ chế lấy được gì của creator nộp việc không đạt | `research/attack_cost.py` |
| Kiểm thử luật (72 kiểm thử) và 4 kiểm thử bất biến có sinh ngẫu nhiên | Xác nhận hợp đồng làm đúng luật, tiền không sinh ra hay mất đi | `contracts/test/` |
| Cài lỗi cố ý (mutation) | Xác nhận bộ kiểm thử bắt được lỗi | kết quả ở mục 5.5 |
| Kịch bản đầu-cuối trên chain local | Xác nhận toàn hệ thống chạy với số tiền chính xác | `app/scripts/seed.mjs` |
| Thử nghiệm sơ bộ trong nhóm, 30 vụ có đáp án | Ước lượng độ chính xác của người chấm | `research/pilot/` |

Tham số của mô hình: `p` là xác suất một Judge trung thực chấm đúng, `q` là xác suất Judge
vắng mặt, `a` là phần vé do một kẻ tấn công luôn bỏ phiếu PASS nắm giữ. Khoảng giá trị được
lấy từ số đo công bố của các hệ thống tòa phi tập trung đang chạy: `p` từ 0,67 đến 0,89, `q`
từ 5,8% đến 31% (xem `reports/Khắc phục giới hạn tòa Judge.md`).

## 5. Kết quả

### 5.1 So sánh các bộ luật tòa

Với `p` = 0,8 và `q` = 0,1:

| Bộ luật | Việc không đạt được trả, không ai kháng cáo | Có người kháng cáo | Kẻ tấn công giữ 20% vé, không ai kháng cáo | Việc đạt bị từ chối |
| --- | --- | --- | --- | --- |
| v1.1: một tòa 3 Judge | 17,9% | 17,9% | 51,2% | 2,1% |
| v1.2: hai bên đều kháng cáo được | 32,4% | 17,9% | 75,6% | 1,1% |
| v1.3: PASS cần ba phiếu, chỉ PASS bị kháng cáo | 7,0% | 0,4% | 34,8% | 2,9% |
| v1.5: v1.3 thêm hai ghế dự bị | 8,3% | 0,5% | 37,9% | 1,4% |

Phát hiện 1: quyền kháng cáo của creator có hại. Nó cho creator gian lận thêm một lần bốc
thăm, trong khi người tài trợ thụ động không dùng quyền của mình.

Phát hiện 2: biện pháp có tác dụng khi không ai hành động là đòi nhiều phiếu PASS hơn, vì nó
nằm sẵn trong luật chứ không cần ai khởi động.

### 5.2 Độ nhạy

Trên cả 288 điểm, thứ tự v1.3 tốt hơn v1.1 tốt hơn v1.2 (về tiền trả cho việc không đạt)
không đổi. Điểm yếu lộ ra là v1.3 nhạy với Judge vắng: khi `q` = 31%, nó từ chối 11–32% việc
đạt. Hai ghế dự bị đưa con số này về 0,6–10,7%. Cái giá của ghế dự bị: kẻ tấn công không bao
giờ vắng nên hưởng lợi nhiều nhất; ở 9 trên 288 điểm (kẻ tấn công giữ 20–30% vé, Judge vắng
31%) v1.5 trả cho việc không đạt nhiều hơn cả v1.1.

### 5.2b Bộ luật đã chọn so với các luật có thể chọn

Thay vì chỉ so các phiên bản đã viết, `research/design_space.py` quét 130 luật: tòa đầu 3 hay
5 ghế; PASS lệch thì cho qua, lấy thêm Judge, hay tính là FAIL; 0 đến 2 ghế dự bị; soát lại
0 đến 100% phán quyết PASS dù không ai kháng cáo. Mỗi luật có ba chi phí: việc không đạt được
trả, việc đạt bị từ chối, số phí Judge.

- Không luật nào hơn v1.5 ở cả ba chi phí.
- Soát lại ngẫu nhiên phán quyết PASS chỉ hòa vốn khi hơn 56% bản nộp là việc không đạt (phí
  1% mỗi Judge). Kháng cáo có người đặt cược, chỉ tốn tiền khi có người nghi ngờ, là công cụ
  đúng; vì vậy v1.6 hạ rào cản kháng cáo bằng cách cho góp chung tiền cược.
- Tòa đầu 5 ghế giảm một nửa cả hai loại sai (8,3% còn 4,1%; 1,4% còn 0,7%) với giá khoảng
  2,5 phí Judge mỗi lần nộp. Từ v1.7 creator chọn được, đi cùng tòa kháng cáo 7 ghế.
- Ở điểm xấu nhất của lưới, luật nào cũng hỏng một phía: hoặc từ chối ít nhất 53% việc đạt,
  hoặc trả cho việc không đạt ở ít nhất 52% số vụ.

### 5.2c Gian lận có lãi không

`research/attack_cost.py` tính lãi kỳ vọng của creator nộp việc không đạt, theo phần ngân
sách milestone (Judge đúng 80%, vắng 10%, cọc mỗi ghế 5%):

| Vé của kẻ gian lận | Không ai kháng cáo: được trả | Luôn có kháng cáo: được trả | Cọc Judge mất (kỳ vọng) | Tiền đặt cọc đủ để hết lãi, không ai kháng cáo |
| --- | --- | --- | --- | --- |
| 0% | 8,3% | 0,5% | 0 | 9,0% |
| 10% | 21,0% | 3,2% | 0,9% | 26,5% |
| 20% | 37,9% | 11,2% | 2,1% | 60,9% |
| 30% | 56,0% | 26,4% | 2,9% | 127% |

Trước v1.6 creator không mất gì khi nộp việc không đạt, nên việc đó luôn có lãi. Tiền đặt cọc
10% làm nó lỗ khi kẻ gian lận không giữ vé nào, đồng thời bù cho người góp khoản phí Judge của
milestone hỏng. Mức phạt cọc của Judge không đủ răn đe: nhiều nhất 25% ngân sách, và chỉ khi
có người kháng cáo. Với người vừa là creator vừa giữ nhiều ví Judge, không mức đặt cọc hợp lý
nào đủ; đây là giới hạn của mọi cơ chế chỉ dựa vào tiền cọc (mục 6).

### 5.3 Hai cách gọi vốn

Dự án 4 milestone bằng nhau, `p` = 0,8, `q` = 0,1:

| Hạng mục | Một lần | Theo milestone |
| --- | --- | --- |
| Vốn bị khóa (ngân sách × kỳ) | 10 | 4 |
| Tiền nằm dưới sai số của tòa khi creator bỏ dở | 4 ngân sách | 1 ngân sách |
| Creator làm tốt được trả đủ, khi 90% vòng sau đủ vốn | 88,9% | 64,8% |

Để creator làm tốt nhận được 90% so với cách gọi một lần, tỉ lệ vòng sau đủ vốn phải đạt
79,7% với 2 milestone, 92,8% với 4 và 96,8% với 8. Gọi vốn theo milestone vì vậy hợp với dự
án ít milestone và người tài trợ có theo dõi.

### 5.4 Thử nghiệm sơ bộ trong nhóm

**[CẦN BỔ SUNG]** sau khi các thành viên chấm xong bộ 30 vụ: chạy
`python research/pilot/analyze.py` và điền độ chính xác kèm khoảng tin cậy, độ chính xác theo
độ khó, và tỉ lệ hai người cùng sai so với mức độc lập.

### 5.5 Hợp đồng và sản phẩm

- 72 kiểm thử luật và 4 bất biến đều qua. Bất biến gồm: số dư token của hai hợp đồng luôn bằng
  tổng các khoản còn nợ; creator chỉ được ghi có sau PASS chung cuộc; mọi campaign đều kết
  thúc được.
- 46 lỗi cài cố ý qua năm đợt (12, 6, 10, 10 và 8) đều bị bộ kiểm thử bắt. Hai lỗi lọt ở lần chạy đầu
  đã dẫn tới hai kiểm thử mới.
- Kịch bản mẫu chạy trọn 4 campaign trên chain local, có đủ: FAIL rồi nộp lại, tòa mở rộng,
  kháng cáo thành công do hai người cùng góp tiền cược, phạt Judge, creator mất tiền đặt cọc,
  gọi vốn theo milestone, ghế dự bị thay ghế vắng.

## 6. Giới hạn

- **Một người nhiều ví.** Mỗi ví một vé không cản được người nhiều vốn chia tiền ra nhiều ví.
  Các nghiên cứu đã công bố cho thấy mọi quy tắc chỉ dựa vào số dư ví đều bị chia ví vô hiệu
  hóa; chi phí tấn công tăng tuyến tính theo tiền cọc. Cơ chế giới hạn thiệt hại bằng cọc theo
  giá trị milestone, không loại bỏ được tấn công.
- **Hối lộ.** Phiếu được công khai sau reveal, nên Judge chứng minh được mình đã bỏ phiếu gì.
- **Lỗi tương quan.** Mô hình giả định các Judge sai độc lập. Nếu bằng chứng gây hiểu lầm cho
  mọi người như nhau, tòa thứ hai không sửa được gì; mọi con số về kháng cáo là cận trên.
- **Chưa có người dùng thật.** `p`, `q`, tỉ lệ vòng sau đủ vốn đều lấy từ hệ thống khác hoặc
  giả định. Thử nghiệm trong nhóm là mẫu nhỏ, người chấm biết cơ chế.
- **Tiền đặt cọc 10% chỉ răn đe ở điểm chuẩn.** Judge đúng 67% thì cần khoảng 40%; và nó là
  rào cản vốn với creator làm thật.
- **Ghế dự bị không được trả công khi không cần đến**, nên động lực tham gia của họ yếu.

## 7. Kết luận

Với bài toán chi tiền theo milestone, luật tòa nên bất đối xứng theo hậu quả: khó PASS hơn
FAIL, và chỉ PASS bị xét lại. Quyền kháng cáo đối xứng, nghe có vẻ công bằng, lại làm người
tài trợ thiệt hơn. Hai cách gọi vốn không cách nào hơn hẳn: một lần bảo vệ creator làm tốt,
theo milestone bảo vệ người tài trợ, nên hệ thống để creator chọn và hiển thị rõ lựa chọn đó.
Luật đếm phiếu đã ở trên đường biên: muốn giảm sai thêm thì phải trả thêm phí. Chỗ còn cải
thiện được là động cơ: người nộp phải có gì để mất, và người nghi ngờ phải dễ lên tiếng.

## 8. Quá trình thực hiện

Nhật ký `docs/DECISIONS.md` ghi 43 quyết định kèm ngày và lý do; `docs/SPEC.md` đi qua tám
phiên bản (1.0 đến 1.7), mỗi phiên bản là một commit. **[CẦN BỔ SUNG]** phân công trong nhóm
và mốc thời gian theo yêu cầu của trường.

## 9. Tái lập kết quả

```text
python research/appeal_model.py        bảng 5.1
python research/sensitivity.py         mục 5.2 và ngưỡng ở 5.3
python research/design_space.py        mục 5.2b
python research/attack_cost.py         bảng 5.2c
python research/funding_model.py       bảng 5.3
cd contracts && forge test             kiểm thử hợp đồng (trong WSL)
npm run dev, rồi npm run seed          sản phẩm và kịch bản mẫu
```

## Tài liệu tham khảo

**[CẦN BỔ SUNG]** theo định dạng của trường. Danh sách nguồn kèm đường dẫn nằm cuối
`reports/Khắc phục giới hạn tòa Judge.md` và trong `research_notes/`.
