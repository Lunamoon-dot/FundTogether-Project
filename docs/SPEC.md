# FundTogether — SPEC v1.7

Tài liệu chuẩn duy nhất. Mã lệch với tài liệu này là lỗi của một trong hai và phải sửa ngay.
Mọi thay đổi luật là một phiên bản mới (v1.1, …) và có một dòng trong `DECISIONS.md`.

## 1. Hệ thống làm gì

Bất kỳ ví nào cũng tạo được một campaign xin tài trợ cho một gói công việc chia thành các
milestone. Người tài trợ (backer) nạp token vào escrow. Tiền chỉ đến tay người tạo (creator)
theo từng milestone, sau khi các Judge được chọn ngẫu nhiên cho đủ ba phiếu PASS cho bằng chứng
của milestone đó và không tòa kháng cáo nào lật lại. Không admin, server hay database nào có quyền duyệt, trả tiền hay hoàn tiền.

Phạm vi: chain Anvil local, một token ERC-20 giả (MockUSDC, 6 chữ số thập phân) dùng cho cả
đóng góp lẫn tiền cọc của Judge. Không tiền thật, không chain công khai.

Loại công việc không bị giới hạn (mã nguồn mở, nghiên cứu, nội dung, thiết kế…). Hợp đồng không
biết và không phân nhánh theo loại công việc. Backer không nhận sản phẩm nào từ hợp đồng; thứ
họ nhận là bảo đảm rằng tiền chỉ được chi khi kết quả đã được kiểm chứng.

## 2. Thành phần

| Thành phần | Trách nhiệm |
| --- | --- |
| `CampaignEscrow` | Điều khoản campaign, đóng góp, milestone, kháng cáo, chi cho creator, hoàn tiền. Giữ toàn bộ tiền của backer và tiền cược kháng cáo. |
| `JudgeCourt` | Tiền cọc của Judge, lập tòa bằng vé, commit–reveal, lý do của Judge, phán quyết, phí, giữ và phạt tiền cọc của Judge. Do `CampaignEscrow` tạo ra trong constructor; chỉ escrow mở, chốt và giải tỏa được vụ xét. |
| `MockUSDC` | Token thử nghiệm, ai cũng mint được. |
| Giao diện web | Đọc trạng thái và event thẳng từ chain, gửi giao dịch bằng ví. |

Hệ thống không có server, database hay indexer. Mô tả campaign và bằng chứng là chuỗi JSON đi kèm
giao dịch: hợp đồng phát chuỗi đó trong event và chỉ lưu `keccak256` của nó.

## 3. Tham số

Đặt một lần lúc triển khai, không đổi được.

| Tham số | Ý nghĩa | Giá trị demo |
| --- | --- | --- |
| `minContribution` | Mức góp tối thiểu | 1 USDC |
| `correctionWindow` | Thời gian nộp lại sau khi bị FAIL | 3 ngày |
| `appealWindow` | Thời gian được kháng cáo sau một phán quyết PASS | 2 ngày |
| `depositBps` | Tiền đặt cọc của creator cho mỗi milestone, theo tỉ lệ ngân sách của nó | 1000 (10%) |
| `stakeFloor` | Mức cọc tối thiểu cho một ghế | 20 USDC |
| `stakeRateBps` | Tỉ lệ ngân sách milestone mà mỗi ghế phải cọc | 500 (5%) |
| `stakeMaturity` | Thời gian tiền cọc phải nằm yên trước khi vụ xét mở | 0 ở local, 1 ngày trên Arc testnet |
| `drawWindow` | Thời gian nhận ghế kể từ khi mở vụ xét | 1 ngày |
| `commitWindow` | Thời gian commit sau hạn nhận ghế | 1 ngày |
| `revealWindow` | Thời gian reveal sau hạn commit | 1 ngày |

Hằng số: tối đa 8 milestone; chuỗi JSON tối đa 8.192 byte; lý do của Judge tối đa 2.048 byte;
tòa đầu `n` = 3 hoặc 5 ghế do creator chọn (luật 1b), tòa mở rộng 2 ghế, tòa kháng cáo `n + 2`
ghế, mỗi tòa thêm tối đa 2 ghế dự bị; tiền cược kháng cáo `(n + 5) f_i`.

## 4. Luật

### 4.1 Campaign và gọi vốn

1. `createCampaign` đóng băng: goal `G`, hạn gọi vốn, cách gọi vốn (`roundWindow`, xem luật
   4a), tỉ lệ phí Judge `r` (phần vạn), danh sách
   milestone (ngân sách `b_i`, thời hạn nộp `w_i`) và chuỗi mô tả (gồm tiêu chí nghiệm thu của
   từng milestone). Phí cho mỗi Judge ở milestone `i` là `f_i = ⌊b_i × r / 10.000⌋`. Điều kiện:
   1–8 milestone, `Σ b_i = G`, `f_i > 0` và `b_i > (4n + 8) f_i` với mọi `i` (tức `r` dưới 5%
   khi `n = 3`, dưới 3,57% khi `n = 5`).
1b. `createCampaign` cũng đóng băng số ghế `n` của tòa đầu: 3 hoặc 5. Các luật dưới đây viết
   cho `n = 3`; với `n = 5` đọc như sau: tòa đầu 5 Judge, quorum 3; PASS cần đủ 5 phiếu PASS
   (luật 13b: tòa đầu PASS với ít hơn 5 phiếu PASS thì mở tòa mở rộng 2 Judge, một phiếu PASS
   ở đó là đủ); tòa kháng cáo 7 Judge, 4 phiếu FAIL lật phán quyết; tiền cược `10 f_i`; phạt
   toàn bộ khi tòa kháng cáo có 6 hoặc 7 phiếu FAIL, một nửa nếu ít hơn (luật 25); phí tính
   vào một milestone không quá `28 f_i`.
2. `contribute` chỉ nhận khi còn hạn, không vượt `G`, và mỗi lần góp ít nhất `minContribution`
   (hoặc đúng phần còn thiếu nếu phần đó nhỏ hơn).
3. Đủ `G`: campaign chuyển sang `ACTIVE`, milestone 0 bắt đầu tính hạn nộp. Không ai được trả gì.
4. Hết hạn mà chưa đủ `G`: campaign chuyển sang `REFUNDING`, backer nhận lại 100%.

Luật 2–4 mô tả cách **gọi vốn một lần** (`roundWindow = 0`). Creator có thể chọn **gọi vốn theo
từng milestone** (`roundWindow > 0`); khi đó:

4a. Mỗi milestone có một vòng góp riêng, nhận đúng `b_i`. Vòng của milestone 0 đóng ở hạn gọi
    vốn. Luật 2 và 3 áp dụng cho từng vòng: vòng đủ thì campaign sang `ACTIVE` và milestone đó
    bắt đầu tính hạn nộp.
4b. Khi milestone `i` được trả (PASS chung cuộc) và chưa phải milestone cuối, campaign quay lại
    `FUNDING` và mở vòng cho milestone `i+1`, hạn là `roundWindow` kể từ lúc đó. Creator không
    nộp được bằng chứng khi vòng chưa đủ.
4c. Vòng hết hạn mà chưa đủ: campaign sang `REFUNDING` (`FUNDING_FAILED`); tiền của vòng đó
    được hoàn 100%. Trong mọi trường hợp kết thúc, chỉ tiền của vòng đang mở hoặc đang làm
    được hoàn; tiền các vòng trước đã trả cho milestone đã nghiệm thu.
4d. Ai đã góp ở bất kỳ vòng nào đều là backer của campaign: không được ngồi tòa của campaign đó.

### 4.2 Milestone

5. Creator gọi `submitEvidence` với chuỗi bằng chứng trước hạn nộp. Hợp đồng mở một vụ xét
   cho tòa đầu gồm 3 Judge.
   Quá hạn mà chưa nộp: `REFUNDING` (lý do `SUBMISSION_MISSED`).
5b. Bản nộp đầu tiên của mỗi milestone kèm tiền đặt cọc của creator, bằng `depositBps` của
   `b_i`. Không có tiền đặt cọc thì không nộp được. Bản nộp lại (luật 7) không cần đặt thêm.
5c. Tiền đặt cọc trả lại đủ cho creator khi milestone có phán quyết chung cuộc PASS, và khi
   campaign kết thúc vì `PROTOCOL_FAIL`. Nó nhập vào quỹ hoàn (luật 17) khi campaign kết thúc
   mà milestone đó đã có ít nhất một bản nộp: FAIL chung cuộc lần hai, hoặc creator không
   nộp lại sau một FAIL. Creator chưa nộp gì thì chưa đặt cọc, nên không mất gì.
6. Phán quyết chung cuộc PASS: creator được ghi có `b_i` trừ tổng phí Judge đã tính vào
   milestone đó, và milestone kế tiếp bắt đầu. Milestone cuối PASS: campaign `COMPLETED`.
7. Phán quyết chung cuộc FAIL lần đầu: creator được nộp lại đúng một lần trong
   `correctionWindow`; bản nộp lại được xét từ đầu (tòa mới, có thể bị kháng cáo lần nữa). Không đổi
   được tiêu chí hay ngân sách. FAIL chung cuộc lần hai: `REFUNDING` (lý do `VERDICT_FAIL`).
8. Tòa đầu hoặc tòa mở rộng vô hiệu: lập lại đúng một lần cho cùng bản nộp, loại Judge của
   mọi tòa trước đó trên cùng bản nộp. Vô hiệu lần hai: `REFUNDING` (lý do `PROTOCOL_FAIL`).
   Kết cục này không nói gì về chất lượng công việc. Tòa kháng cáo vô hiệu: xem luật 27.

### 4.3 Tòa

9. Ai cũng làm Judge được bằng cách nạp tiền cọc (`stake`), và rút ra bất cứ lúc nào khi không
   giữ ghế, trừ phần đang bị giữ theo luật 16. Một ví giữ tối đa một ghế tại một thời điểm.
   - **9a. Cọc theo giá trị.** Mỗi vụ xét yêu cầu mỗi ghế cọc
     `max(stakeFloor, ⌈ngân sách milestone × stakeRateBps / 10.000⌉)`. Số này được khóa khi nhận
     ghế. Cọc nhiều hơn không thêm phiếu, không thêm vé, không tăng phí.
   - **9b. Cọc phải có trước.** Chỉ tính tiền cọc mà lần nạp gần nhất cách lúc vụ xét mở ít nhất
     `stakeMaturity`. Nạp thêm sau khi vụ xét mở không giúp đủ điều kiện cho vụ đó.
10. Lập tòa bằng vé.
    - Khi vụ xét mở, hạt giống của nó là hash của chính block mở vụ xét: lúc giao dịch chạy
      chưa ai biết giá trị này. Từ block kế tiếp, ai cũng gọi được `fixSeed` để ghi lại nó.
    - Vé của một ví là `keccak256(hạt giống, địa chỉ ví)`; càng nhỏ càng tốt. Vé không phụ
      thuộc vào bất cứ thứ gì người tham gia thay đổi được sau khi vụ xét mở.
    - Trong `drawWindow`, Judge đủ điều kiện tự gọi `claimSeat`. Tòa `n` ghế nhận tối đa
      `n + 2` Judge. Khi đã đủ, vé nhỏ hơn thay thế vé lớn nhất đang giữ ghế. Hết hạn, `n` vé
      nhỏ nhất là ghế chính của tòa, hai vé kế tiếp là ghế dự bị (luật 10b).
    - Không được nhận ghế: creator, mọi backer của campaign đó, Judge đã tham gia một tòa
      trước trên cùng bản nộp (ghế chính, hoặc ghế dự bị đã commit), ví không đủ cọc chưa bị
      giữ theo 9a và 9b, ví đang giữ ghế khác.
    - Hết hạn mà chưa đủ `n` ghế chính, hoặc hạt giống không được ghi lại kịp khi chain còn
      nhớ hash của block: tòa vô hiệu, không ai bị phạt.
    - **10b. Ghế dự bị.** Ghế dự bị cũng khóa cọc, commit và reveal như ghế chính. Khi chốt,
      tòa đếm `n` phiếu đã reveal đầu tiên theo thứ tự vé: phiếu của ghế dự bị được tính thay
      cho ghế chính không bỏ phiếu. Ghế dự bị không buộc phải commit; nhưng đã commit mà không
      reveal thì bị phạt như ghế chính (nếu không, nó có thể chờ xem phiếu người khác rồi mới
      quyết định reveal). Phiếu dự bị không được tính thì không nhận phí, không bị phạt, không
      bị giữ cọc.
11. Commit: `keccak256(abi.encode(chainId, địa chỉ JudgeCourt, caseId, judge, vote, salt,
    keccak256(lý do)))`. `caseId` gắn duy nhất với campaign, milestone và hash bằng chứng.
12. Reveal mở khi mọi ghế (kể cả dự bị) đã commit hoặc khi hết hạn commit, và đóng khi hết
    `revealWindow`.
13. Chốt vụ xét khi mọi ghế đã commit đều đã reveal (và không ai còn commit được nữa), hoặc
    khi hết hạn reveal. Tòa `n` ghế cần
    `⌈n / 2⌉` phiếu reveal giống nhau để có phán quyết (2 trên 3, 1 trên 2, 3 trên 5), xét PASS
    trước. Ngược lại: tòa vô hiệu.
    - **13a. Lý do công khai, khóa từ lúc commit.** Mỗi lần reveal phải kèm một chuỗi lý do
      không rỗng, và chuỗi đó phải khớp với hash đã nằm trong commit. Judge vì vậy viết lý do
      trước khi biết phiếu hay lý do của người khác. Hợp đồng phát chuỗi đó trong event và ghi
      lại số block để đọc lại, không lưu nội dung.
    - **13b. PASS cần ba phiếu PASS.** Tòa đầu phán PASS với cả ba phiếu PASS: bản nộp được
      PASS tạm thời. Tòa đầu phán PASS nhưng chỉ có hai phiếu PASS: hợp đồng tự mở tòa mở rộng
      gồm 2 Judge mới trên cùng bản nộp. Một phiếu PASS từ tòa mở rộng là đủ ba: PASS tạm
      thời. Tòa mở rộng có phiếu nhưng không có phiếu PASS nào: FAIL. Tòa đầu phán FAIL (hai
      phiếu FAIL): FAIL ngay, không mở rộng.

### 4.4 Tiền của Judge

14. Tòa có phán quyết: mỗi Judge có phiếu được tính nhận `f_i`, bất kể phiếu của họ là PASS hay FAIL và
    bất kể thuộc đa số hay thiểu số. Tòa vô hiệu: không ai nhận phí.
15. Ghế chính không reveal (kể cả không commit), và ghế dự bị đã commit mà không reveal, mất
    phần cọc của vụ đó (theo 9a), trong mọi trường hợp. Số
    tiền đó chia đều cho các Judge có phiếu được tính của cùng tòa; phần lẻ, hoặc toàn bộ nếu không ai
    reveal, bị khóa vĩnh viễn trong `JudgeCourt`.
16. Judge đã reveal được tự do nhận ghế khác. Riêng Judge có phiếu PASS được tính trong một phán
    quyết PASS của tòa đầu hoặc tòa mở rộng: phần cọc của vụ đó bị giữ (không rút được, không
    dùng cho ghế khác) cho tới khi phán quyết thành chung cuộc. Judge bỏ phiếu FAIL, và Judge
    của tòa kháng cáo, không bị giữ gì.

### 4.5 Kháng cáo

22. FAIL là chung cuộc ngay: creator không kháng cáo được, cơ hội thứ hai của creator là lần
    nộp lại (luật 7). PASS là tạm thời: nó thành chung cuộc khi hết `appealWindow` mà không ai
    kháng cáo, và chỉ khi đó mới áp dụng luật 6. Phí của mỗi tòa được trả ngay khi tòa đó ra
    phán quyết.
23. Bất kỳ ví nào cũng kháng cáo được một PASS tạm thời, một lần cho mỗi bản nộp. Kháng cáo
    cần tiền cược `8 f_i`: `5 f_i` là phí tối đa của tòa kháng cáo, `3 f_i` là khoản bồi thường
    cho creator nếu kháng cáo không đổi được gì. Không có bỏ phiếu theo số tiền đã góp.
23b. Tiền cược có thể do nhiều ví cùng góp trong `appealWindow`. Mỗi phần góp ít nhất `f_i`,
    hoặc đúng bằng phần còn thiếu; không ai góp được quá phần còn thiếu. Tòa kháng cáo mở
    ngay khi đủ tiền cược. Hết hạn mà chưa đủ: mọi phần góp được trả lại và PASS thành chung
    cuộc. Mọi khoản mà luật 25–27 trả cho "người kháng cáo" được chia theo tỉ lệ đã góp;
    phần lẻ do làm tròn về ví góp cuối cùng.
24. Tòa kháng cáo gồm 5 Judge, lập theo luật 9–13 với hạt giống mới (hash của block mở tòa
    kháng cáo), và loại Judge của mọi tòa trước đó trên cùng bản nộp. Nó xét lại đúng bản nộp
    và tiêu chí đó. Ba phiếu FAIL lật phán quyết thành FAIL chung cuộc; ba phiếu PASS giữ
    nguyên PASS, chung cuộc.
25. Lật được (FAIL): mỗi Judge đã bỏ phiếu PASS ở tòa đầu và tòa mở rộng mất phần cọc bị giữ
    của vụ đó: toàn bộ nếu tòa kháng cáo có 4 hoặc 5 phiếu FAIL, một nửa nếu chỉ 3 phiếu.
    Người kháng cáo nhận lại đủ tiền cược cộng một nửa số tiền phạt. Nửa còn lại trả phí tòa
    kháng cáo, rồi hoàn lại phí mà bản nộp này đã làm milestone tốn; còn thừa nữa thì cũng về
    người kháng cáo. Nếu nửa đó không đủ trả phí tòa kháng cáo, phần thiếu tính vào milestone.
26. Không lật được (PASS): tiền cọc bị giữ được nhả, không ai bị phạt. Phí tòa kháng cáo trả từ
    tiền cược; creator nhận `3 f_i` bồi thường; phần còn thừa (khi có Judge không reveal) trả
    lại người kháng cáo. Milestone không mất gì thêm.
27. Tòa kháng cáo vô hiệu được lập lại một lần. Vô hiệu lần hai: PASS thành chung cuộc, tiền
    cược trả lại đủ, không ai bị phạt.

### 4.6 Hoàn tiền và sổ sách

17. Khi vào `REFUNDING`, quỹ hoàn được chốt: `refundPool = raised − đã ghi có cho creator − phí
    Judge đã trả + tiền đặt cọc của creator bị mất (luật 5c)`. Mỗi backer tự nhận `đóng góp × refundPool / raised`, đúng một lần. Milestone
    đã trả không bị đảo ngược. Với gọi vốn theo từng milestone, `đóng góp` và `raised` trong
    công thức chia là của vòng hiện tại (luật 4c); `refundPool` khi đó bằng tiền của vòng ấy trừ
    phí Judge mà milestone ấy đã trả.
18. Mọi khoản chi là pull: creator, Judge và backer tự rút. Mọi số tiền là số nguyên.
19. Bất biến, đúng sau mọi giao dịch:
    - số dư token của escrow `= Σ (raised − creator đã rút − phí Judge đã trả − đã hoàn) + tiền đặt cọc bị mất đã nhập quỹ hoàn + tiền cược kháng cáo đang giữ + tiền đặt cọc của creator đang giữ + các khoản chờ rút (tiền cược và tiền đặt cọc trả lại, thưởng, bồi thường)`;
    - số dư token của tòa `= tổng tiền cọc của Judge + số dư chờ rút + phần bị khóa`;
    - creator chỉ được ghi có sau phán quyết chung cuộc PASS, và không quá `b_i` cho mỗi milestone;
    - phí tính vào một milestone không quá `(4n + 8) f_i`, luôn nhỏ hơn `b_i`;
    - tiền cọc của mỗi Judge không nhỏ hơn phần đang bị giữ cộng phần của ghế đang ngồi; khi
      mọi campaign đã kết thúc thì không còn đồng cọc nào bị giữ.

### 4.7 Quyền hạn và lối ra

20. Không admin, không nâng cấp, không quyền riêng cho bất kỳ địa chỉ nào ngoài vai trò trong luật.
21. Mọi trạng thái đều có lối ra theo hạn chót, và mọi bước chuyển theo hạn chót đều ai gọi
    cũng được qua `settle(campaignId)`. `settle` là điểm duy nhất áp phán quyết của tòa vào
    campaign: tòa không tự chốt, nên không có bước đồng bộ nào giữa hai hợp đồng.

## 5. Trạng thái

```text
Campaign:   FUNDING ──đủ goal──▶ ACTIVE ──milestone cuối PASS──▶ COMPLETED
               │  ▲                 │
               │  └─ milestone PASS, mở vòng kế (chỉ khi gọi vốn theo milestone)
               │                    │
               └──hết hạn──▶ REFUNDING ◀──SUBMISSION_MISSED / VERDICT_FAIL / PROTOCOL_FAIL

Milestone:  AWAITING ──submitEvidence──▶ IN_REVIEW (tòa đầu, 3 Judge)
               ▲                           │
               │                           ├─ 2 phiếu FAIL ─────────────────────────▶ FAIL
               │                           ├─ 3 phiếu PASS ─────────────────────────▶ APPEALABLE
               │                           └─ 2 phiếu PASS ─▶ tòa mở rộng (2 Judge)
               │                                               ├─ có phiếu PASS ────▶ APPEALABLE
               │                                               └─ không phiếu PASS ─▶ FAIL
               │
               │            APPEALABLE ──hết hạn, không ai kháng cáo──▶ PAID
               │                └──kháng cáo──▶ IN_REVIEW (tòa kháng cáo, 5 Judge)
               │                                  ├─ 3 phiếu PASS, hoặc vô hiệu hai lần ─▶ PAID
               │                                  └─ 3 phiếu FAIL ──────────────────────▶ FAIL
               │
               └── FAIL lần đầu (được nộp lại)        FAIL lần hai ──▶ REFUNDING

Vụ xét:     nhận ghế ──hết hạn, đủ ghế──▶ bỏ phiếu ──settle──▶ CLOSED (PASS | FAIL | VOID)
               └──hết hạn, thiếu ghế──settle──▶ CLOSED (VOID)
```

## 6. Định dạng dữ liệu off-chain

Hợp đồng không kiểm tra nội dung các chuỗi này; giao diện và Judge dựa vào chúng.

Các chuỗi chỉ nằm trong event. `textBlocks(campaignId)` trả về số block của event tạo campaign
và của từng lần nộp bằng chứng, để đọc lại mà không phải quét chain.

Mô tả campaign:

```json
{
  "version": 1,
  "title": "…",
  "summary": "…",
  "category": "OPEN_SOURCE | RESEARCH | CONTENT | DESIGN | OTHER",
  "links": ["https://…"],
  "milestones": [
    { "title": "…", "criteria": ["Tag v1.4 tồn tại trên repo", "CI của tag đó xanh"] }
  ]
}
```

Tiêu chí nên là checklist mà một người không chuyên sâu kiểm được bằng cách mở đường dẫn.

Bằng chứng:

```json
{
  "version": 1,
  "note": "…",
  "items": [
    { "type": "GIT_COMMIT | GIT_TAG | RELEASE_ARTIFACT | DOCUMENT | MEDIA | DATASET | URL",
      "url": "https://…", "ref": "sha hoặc tag", "sha256": "0x… (nếu là tệp)" }
  ]
}
```

Bằng chứng là công khai. Hệ thống không hỗ trợ bằng chứng riêng tư.

## 7. Giới hạn đã biết

Cơ sở của mục này: báo cáo `reports/Khắc phục giới hạn tòa Judge.md` (29/11/2026) và mô hình
`research/appeal_model.py`.

Hai cách gọi vốn (mô hình `research/funding_model.py`): gọi vốn theo từng milestone giảm vốn
bị khóa và phần tiền đặt dưới sai số của tòa khi creator bỏ dở, nhưng creator làm tốt vẫn có
thể không được làm hết vì một vòng sau không đủ, và nó chỉ giảm tiền trả cho việc tồi khi backer
thật sự xem kết quả milestone trước. Tỉ lệ vòng sau đủ vốn và tỉ lệ backer nhận ra việc tồi là
giả định, chưa có số đo.

Ghế dự bị (mô hình `research/appeal_model.py`, bản "v1.5"; `research/sensitivity.py`): khi 31%
Judge vắng mặt và Judge đúng 78%, tỉ lệ việc tốt bị từ chối giảm từ 19,8% xuống 2,9%. Cái giá:
tòa ít khi vô hiệu hơn nên việc tồi cũng dễ qua hơn một chút (5,4% lên 9,8% ở cùng điểm đó), và
kẻ tấn công không bao giờ vắng nên hưởng lợi nhiều nhất: với 20–30% số vé và 31% Judge vắng,
tỉ lệ việc tồi được trả cao hơn cả bản v1.1 ở 9 trên 288 điểm đã quét. Ghế dự bị không được
trả công khi không cần đến, nên động lực tham gia của họ yếu; mô hình giả định họ tham gia như
mọi Judge khác.

Các luật tòa đã chọn so với những luật có thể chọn (`research/design_space.py`): quét 130 luật
(tòa đầu 3 hay 5 ghế; PASS lệch thì cho qua, lấy thêm Judge, hay FAIL; 0–2 ghế dự bị; soát lại
0–100% phán quyết PASS dù không ai kháng cáo) theo ba chi phí: việc tồi được trả, việc tốt bị
từ chối, số phí Judge phải trả. Không luật nào hơn bản hiện tại ở cả ba; mọi cải thiện ở một
cột đều trả bằng cột khác. Ba điều rút ra:

- Soát lại ngẫu nhiên phán quyết PASS mà không cần người kháng cáo chỉ đáng tiền khi hơn một
  nửa số bản nộp là việc tồi (phí 1% mỗi Judge). Vì vậy cơ chế giữ kháng cáo có người đặt cược
  làm công cụ chính, và điểm cần củng cố là rào cản đối với người kháng cáo.
- Tòa đầu 5 ghế giảm một nửa cả hai loại sai (việc tồi được trả 8,3% còn 4,1%, việc tốt bị từ
  chối 1,4% còn 0,7%) với giá khoảng 2,5 phí Judge mỗi lần nộp. Từ v1.7 creator chọn được
  (luật 1b), đi cùng tòa kháng cáo 7 ghế: khi có người kháng cáo, việc tồi được trả 0,14% thay
  vì 0,49%. Nó không giúp khi Judge vừa kém vừa hay vắng (đúng 67%, vắng 31%: việc tốt bị từ
  chối 11,2% so với 10,7%), và một lần nộp cần tới 14 Judge khác nhau thay vì 10.
- Ở điểm xấu nhất của lưới (kẻ tấn công giữ tới 30% số vé, Judge đúng 67%), luật nào cũng hỏng
  một trong hai phía: các luật coi PASS lệch là FAIL từ chối ít nhất 53% việc tốt, mọi luật còn
  lại trả cho việc tồi ở ít nhất 52% số vụ, kể cả khi soát lại mọi phán quyết PASS. Luật tòa
  không sửa được điểm này; nó thuộc về chi phí của kẻ tấn công (mức cọc, mức phạt).

Gian lận có lãi không (`research/attack_cost.py`): trước v1.6 creator nộp việc tồi không mất
gì, nên lãi kỳ vọng đúng bằng xác suất được trả (8,3% ngân sách khi không ai kháng cáo). Tiền
đặt cọc 10% làm việc đó lỗ ở điểm chuẩn (cần 9,0% để hòa vốn) và bù cho backer phí Judge của
một milestone bị FAIL. Nó không đủ ở hai trường hợp: Judge kém hơn điểm chuẩn (đúng 67% thì
cần cọc khoảng 40%), và creator kiêm chủ nhiều ví Judge (giữ 10% số vé đã cần cọc 26%, giữ
20% cần 61%). Mức phạt Judge không bù được: nhiều nhất 5 phiếu PASS bị phạt, tức 25% ngân
sách, và chỉ khi có người kháng cáo; ở điểm chuẩn kẻ giữ 20% số vé mất kỳ vọng 2,1% ngân
sách trong khi được trả ở 11,2% số vụ. Cái giá của tiền đặt cọc: creator phải có sẵn 10%
ngân sách milestone đầu, và creator làm tốt vẫn mất nó ở khoảng 1,4% số vụ bị từ chối oan.

Không sửa được trong phạm vi "pool mở, dựa trên tiền cọc, không admin":

- **Một người nhiều ví (Sybil), tức tấn công tuyến tính theo vốn.** Mỗi ví một vé không cản
  được người nhiều vốn: họ chia vốn ra nhiều ví, mỗi ví đúng mức cọc. Mọi quy tắc chỉ dựa vào
  số dư ví đều quy về "vé tỉ lệ với vốn". Ai nắm 20% số vé *đang nhận ghế* vẫn làm việc tồi
  được trả ở khoảng 10% số vụ khi có người kháng cáo và 35% khi không ai kháng cáo (mô hình,
  Judge trung thực đúng 80%). v1.3 làm việc đó tốn tiền thật (mất cọc khi bị lật) thay vì chỉ
  tốn lãi của vốn khóa, nhưng mức phạt tối đa của một vụ vẫn nhỏ hơn ngân sách milestone.
  Hệ quả vận hành: giá trị mỗi milestone phải nhỏ so với tổng cọc của các Judge trung thực
  đang hoạt động, và con số đó phải được đo.
- **Hối lộ.** Phiếu lộ ra lúc reveal, nên người mua phiếu luôn kiểm được và trả tiền sau.
  Chặn triệt để cần một bên điều phối giữ khóa, trái với nguyên tắc không admin. Thành phần
  tòa kháng cáo chỉ được biết sau phán quyết đầu, nên người mua không biết trước phải mua ai.
- **Hai tòa xem cùng một bằng chứng.** Tòa kháng cáo sửa được lỗi riêng lẻ (Judge cẩu thả,
  ghế bị mua, rủi ro bốc thăm), không sửa được lỗi chung như tiêu chí mơ hồ hay bằng chứng gây
  hiểu lầm. Các tỉ lệ của mô hình giả định hai tòa sai độc lập nên là cận lạc quan.
- **Không ai kháng cáo.** Dữ liệu của các hệ tương tự cho thấy kháng cáo hiếm (khoảng 6–7% số
  phán quyết) và hầu như chỉ xảy ra sau phiếu lệch. Luật 13b xử lý phiếu lệch mà không cần ai
  kháng cáo; một PASS sai với cả ba phiếu PASS thì vẫn cần có người chịu đặt cược. Creator
  cũng có thể trả tiền riêng để không ai kháng cáo.
- Judge không được thưởng thêm vì phán đúng; họ chỉ bị phạt khi bỏ phiếu PASS cho một bản nộp
  bị tòa lớn hơn lật lại. Phiếu FAIL sai không bị phạt: creator còn lần nộp lại.
- Hash chứng minh chuỗi bằng chứng không đổi; không chứng minh nội dung đúng, và không bảo đảm
  đường dẫn trong đó còn sống.

Cái giá của v1.3, đã biết và chấp nhận:

- **Việc tốt bị từ chối nhiều hơn một chút và tốn phí hơn.** PASS cần ba phiếu PASS nên theo
  mô hình tỉ lệ việc tốt bị từ chối sau cả hai lần nộp tăng từ 2,1% lên 2,9% (Judge đúng 80%)
  và từ 6,1% lên 9,2% (Judge đúng 70%). Một milestone tốt trả 3 hoặc 5 phí thay vì 3.
- **Cần nhiều Judge hơn.** Một bản nộp có thể cần 3 + 2 + 5 Judge khác nhau, thêm nữa nếu có
  tòa phải lập lại. Thiếu Judge thì tòa mở rộng vô hiệu (campaign hoàn tiền theo luật 8) hoặc
  tòa kháng cáo vô hiệu (PASS được giữ).
- **Mọi PASS chờ thêm `appealWindow`, và tiền cọc của Judge bỏ phiếu PASS bị giữ chừng ấy thời
  gian.** Điều này làm phiếu PASS rủi ro hơn phiếu FAIL một cách có chủ ý: PASS sai làm mất
  tiền của backer vĩnh viễn, FAIL sai còn sửa được.
- **Kháng cáo để làm chậm.** Ai cũng kháng cáo được mọi PASS, mỗi bản nộp một lần; nếu không
  lật được, họ trả phí tòa kháng cáo và bồi thường `3 f_i` cho creator.
- Tòa kháng cáo 5 ghế lật được cả một PASS 4–1 của tòa đầu cộng tòa mở rộng chỉ với 3–2. Khi
  đó mức phạt giảm một nửa; chưa có số liệu để chọn quy tắc tốt hơn.

Chưa làm, đã có phương án (xem báo cáo):

- **Judge phải chủ động nhận ghế.** Ví tốt không nhận ghế thì ghế về tay ví khác. Phương án:
  cho nhận ghế hộ, ghế dự bị theo thứ hạng vé, cờ "sẵn sàng".
- **Hạt giống là hash của block** nên bên tạo block có thể ảnh hưởng, và phải được ghi lại
  trong khoảng 70 phút trên Arc (EIP-2935), nếu không tòa vô hiệu. Phương án thuần hợp đồng:
  ghi hạt giống kèm mọi giao dịch và chứng minh hash cũ bằng chuỗi header. Phương án dựa vào
  bên ngoài: vòng tương lai của drand, đã xác minh được trên Arc nhưng thư viện chưa kiểm toán.
- Sau khi hạt giống được ghi, ai cũng tính được vé của mọi ví, tức biết trước ai có thể ngồi
  tòa trước khi họ bỏ phiếu.
- Lý do là văn bản tự do; chưa có dạng đạt hay không đạt theo từng tiêu chí để máy đọc được.
- **Chưa đo.** Độ chính xác của Judge và tỉ lệ vắng mặt là giả định. Phiếu bầu không đủ để
  đo chúng; cần khoảng 100 vụ có đáp án biết trước trong đợt thử trên testnet.
