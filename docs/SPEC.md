# FundTogether — SPEC v1.2

Tài liệu chuẩn duy nhất. Mã lệch với tài liệu này là lỗi của một trong hai và phải sửa ngay.
Mọi thay đổi luật là một phiên bản mới (v1.1, …) và có một dòng trong `DECISIONS.md`.

## 1. Hệ thống làm gì

Bất kỳ ví nào cũng tạo được một campaign xin tài trợ cho một gói công việc chia thành các
milestone. Người tài trợ (backer) nạp token vào escrow. Tiền chỉ đến tay người tạo (creator)
theo từng milestone, sau khi một tòa 3 Judge được chọn ngẫu nhiên bỏ phiếu PASS cho bằng chứng
của milestone đó. Không admin, server hay database nào có quyền duyệt, trả tiền hay hoàn tiền.

Phạm vi: chain Anvil local, một token ERC-20 giả (MockUSDC, 6 chữ số thập phân) dùng cho cả
đóng góp lẫn tiền cọc của Judge. Không tiền thật, không chain công khai.

Loại công việc không bị giới hạn (mã nguồn mở, nghiên cứu, nội dung, thiết kế…). Hợp đồng không
biết và không phân nhánh theo loại công việc. Backer không nhận sản phẩm nào từ hợp đồng; thứ
họ nhận là bảo đảm rằng tiền chỉ được chi khi kết quả đã được kiểm chứng.

## 2. Thành phần

| Thành phần | Trách nhiệm |
| --- | --- |
| `CampaignEscrow` | Điều khoản campaign, đóng góp, milestone, kháng cáo, chi cho creator, hoàn tiền. Giữ toàn bộ tiền của backer và tiền cược kháng cáo. |
| `JudgeCourt` | Tiền cọc của Judge, lập tòa bằng vé, commit–reveal, lý do của Judge, phán quyết, phí và phạt Judge. Do `CampaignEscrow` tạo ra trong constructor; chỉ escrow mở và chốt được vụ xét. |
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
| `appealWindow` | Thời gian được kháng cáo sau phán quyết của tòa đầu | 2 ngày |
| `stakeFloor` | Mức cọc tối thiểu cho một ghế | 20 USDC |
| `stakeRateBps` | Tỉ lệ ngân sách milestone mà mỗi ghế phải cọc | 500 (5%) |
| `stakeMaturity` | Thời gian tiền cọc phải nằm yên trước khi vụ xét mở | 0 ở local, 1 ngày trên Arc testnet |
| `drawWindow` | Thời gian nhận ghế kể từ khi mở vụ xét | 1 ngày |
| `commitWindow` | Thời gian commit sau hạn nhận ghế | 1 ngày |
| `revealWindow` | Thời gian reveal sau hạn commit | 1 ngày |

Hằng số: tối đa 8 milestone; chuỗi JSON tối đa 8.192 byte; lý do của Judge tối đa 2.048 byte.

## 4. Luật

### 4.1 Campaign và gọi vốn

1. `createCampaign` đóng băng: goal `G`, hạn gọi vốn, tỉ lệ phí Judge `r` (phần vạn), danh sách
   milestone (ngân sách `b_i`, thời hạn nộp `w_i`) và chuỗi mô tả (gồm tiêu chí nghiệm thu của
   từng milestone). Phí cho mỗi Judge ở milestone `i` là `f_i = ⌊b_i × r / 10.000⌋`. Điều kiện:
   1–8 milestone, `Σ b_i = G`, `f_i > 0` và `b_i > 12 f_i` với mọi `i`.
2. `contribute` chỉ nhận khi còn hạn, không vượt `G`, và mỗi lần góp ít nhất `minContribution`
   (hoặc đúng phần còn thiếu nếu phần đó nhỏ hơn).
3. Đủ `G`: campaign chuyển sang `ACTIVE`, milestone 0 bắt đầu tính hạn nộp. Không ai được trả gì.
4. Hết hạn mà chưa đủ `G`: campaign chuyển sang `REFUNDING`, backer nhận lại 100%.

### 4.2 Milestone

5. Creator gọi `submitEvidence` với chuỗi bằng chứng trước hạn nộp. Hợp đồng mở một vụ xét.
   Quá hạn mà chưa nộp: `REFUNDING` (lý do `SUBMISSION_MISSED`).
6. Phán quyết chung cuộc PASS: creator được ghi có `b_i` trừ tổng phí Judge đã tính vào
   milestone đó, và milestone kế tiếp bắt đầu. Milestone cuối PASS: campaign `COMPLETED`.
7. Phán quyết chung cuộc FAIL lần đầu: creator được nộp lại đúng một lần trong
   `correctionWindow`; bản nộp lại được xét từ đầu (tòa mới, quyền kháng cáo mới). Không đổi
   được tiêu chí hay ngân sách. FAIL chung cuộc lần hai: `REFUNDING` (lý do `VERDICT_FAIL`).
8. Tòa đầu vô hiệu: lập lại đúng một lần cho cùng bản nộp, loại Judge của mọi tòa trước đó
   trên cùng bản nộp. Vô hiệu lần hai: `REFUNDING` (lý do `PROTOCOL_FAIL`). Kết cục này không
   nói gì về chất lượng công việc. Tòa kháng cáo vô hiệu: xem luật 27.

### 4.3 Tòa

9. Ai cũng làm Judge được bằng cách nạp tiền cọc (`stake`), và rút ra bất cứ lúc nào khi không
   giữ ghế. Một ví giữ tối đa một ghế tại một thời điểm.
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
    - Trong `drawWindow`, Judge đủ điều kiện tự gọi `claimSeat`. Khi đã đủ ba ghế, vé nhỏ hơn
      thay thế vé lớn nhất đang giữ ghế. Hết hạn, ba vé nhỏ nhất đã nhận ghế là tòa.
    - Không được nhận ghế: creator, mọi backer của campaign đó, Judge của tòa trước nếu là lập
      lại, ví không đủ cọc theo 9a và 9b, ví đang giữ ghế khác.
    - Hết hạn mà chưa đủ ba ghế, hoặc hạt giống không được ghi lại kịp khi chain còn nhớ hash
      của block: tòa vô hiệu, không ai bị phạt.
11. Commit: `keccak256(abi.encode(chainId, địa chỉ JudgeCourt, caseId, judge, vote, salt))`.
    `caseId` gắn duy nhất với campaign, milestone và hash bằng chứng.
12. Reveal mở khi cả ba đã commit hoặc khi hết hạn commit, và đóng khi hết `revealWindow`.
13. Chốt vụ xét khi cả ba đã reveal hoặc khi hết hạn reveal. Có ít nhất hai phiếu reveal trùng
    nhau: đó là phán quyết. Ngược lại: tòa vô hiệu.
    - **13a. Lý do công khai.** Mỗi lần reveal phải kèm một chuỗi lý do không rỗng. Hợp đồng
      phát chuỗi đó trong event và ghi lại số block để đọc lại, không lưu nội dung. Lý do
      không bị ràng buộc từ lúc commit: Judge reveal sau đọc được lý do của người reveal trước.

### 4.4 Tiền của Judge

14. Tòa có phán quyết: mỗi Judge đã reveal nhận `f_i`, bất kể phiếu của họ là PASS hay FAIL và
    bất kể thuộc đa số hay thiểu số. Tòa vô hiệu: không ai nhận phí.
15. Judge đã có ghế trong tòa mà không reveal (kể cả không commit) mất phần cọc của vụ đó
    (theo 9a), trong mọi trường hợp. Số
    tiền đó chia đều cho các Judge đã reveal của cùng tòa; phần lẻ, hoặc toàn bộ nếu không ai
    reveal, bị khóa vĩnh viễn trong `JudgeCourt`.
16. Judge đã reveal giữ nguyên tiền cọc và được tự do nhận ghế khác.

### 4.5 Kháng cáo

22. Phán quyết của tòa đầu là tạm thời. Nó thành chung cuộc khi hết `appealWindow` mà không ai
    kháng cáo, và chỉ khi đó mới áp dụng luật 6 và 7. Phí của tòa đầu được trả ngay khi tòa
    ra phán quyết.
23. Người có quyền kháng cáo là bên chịu thiệt bởi phán quyết: creator với phán quyết FAIL, bất
    kỳ backer nào của campaign với phán quyết PASS. Mỗi bản nộp chỉ được kháng cáo một lần.
    Creator có thể bỏ quyền kháng cáo một phán quyết FAIL bằng cách tự gọi `settle` trước hạn.
24. Người kháng cáo đặt cược `3 f_i`, đúng bằng phí tối đa của tòa kháng cáo. Không có bỏ phiếu
    theo số tiền đã góp: góp nhiều hay chia tiền ra nhiều ví không cho thêm quyền gì.
25. Tòa kháng cáo xét lại đúng bản nộp và tiêu chí đó, lập theo luật 9–13, và loại Judge của mọi
    tòa trước đó trên cùng bản nộp. Phán quyết của nó là chung cuộc.
26. Tiền cược:
    - tòa kháng cáo phán khác tòa đầu: tiền cược trả lại đủ, phí tòa kháng cáo tính vào milestone;
    - tòa kháng cáo phán giống tòa đầu: phí tòa kháng cáo trả từ tiền cược, phần còn thừa (khi có
      Judge không reveal) trả lại. Backer và creator không mất gì thêm.
27. Tòa kháng cáo vô hiệu được lập lại một lần. Vô hiệu lần hai: phán quyết của tòa đầu thành
    chung cuộc và tiền cược trả lại đủ.

### 4.6 Hoàn tiền và sổ sách

17. Khi vào `REFUNDING`, quỹ hoàn được chốt: `refundPool = raised − đã ghi có cho creator − phí
    Judge đã trả`. Mỗi backer tự nhận `đóng góp × refundPool / raised`, đúng một lần. Milestone
    đã trả không bị đảo ngược.
18. Mọi khoản chi là pull: creator, Judge và backer tự rút. Mọi số tiền là số nguyên.
19. Bất biến, đúng sau mọi giao dịch:
    - số dư token của escrow `= Σ (raised − creator đã rút − phí Judge đã trả − đã hoàn) + tiền cược kháng cáo đang giữ`;
    - số dư token của tòa `= tổng tiền cọc của Judge + số dư chờ rút + phần bị khóa`;
    - creator chỉ được ghi có sau phán quyết chung cuộc PASS, và không quá `b_i` cho mỗi milestone;
    - phí tính vào một milestone không quá `12 f_i`, luôn nhỏ hơn `b_i`.

### 4.7 Quyền hạn và lối ra

20. Không admin, không nâng cấp, không quyền riêng cho bất kỳ địa chỉ nào ngoài vai trò trong luật.
21. Mọi trạng thái đều có lối ra theo hạn chót, và mọi bước chuyển theo hạn chót đều ai gọi
    cũng được qua `settle(campaignId)`. `settle` là điểm duy nhất áp phán quyết của tòa vào
    campaign: tòa không tự chốt, nên không có bước đồng bộ nào giữa hai hợp đồng.

## 5. Trạng thái

```text
Campaign:   FUNDING ──đủ goal──▶ ACTIVE ──milestone cuối PASS──▶ COMPLETED
               │                    │
               └──hết hạn──▶ REFUNDING ◀──SUBMISSION_MISSED / VERDICT_FAIL / PROTOCOL_FAIL

Milestone:  AWAITING ──submitEvidence──▶ IN_REVIEW ──tòa đầu phán──▶ APPEALABLE
               ▲                           ▲  │                          │
               │        kháng cáo: tòa mới ┘  └ vô hiệu lần đầu:        hết hạn, hoặc tòa
               │                                lập lại, vẫn IN_REVIEW   kháng cáo phán
               └────────── chung cuộc FAIL lần đầu ◀──────────────────────┤
                                                    chung cuộc PASS ──▶ PAID

Vụ xét:     nhận ghế ──hết hạn, đủ 3 ghế──▶ bỏ phiếu ──settle──▶ CLOSED (PASS | FAIL | VOID)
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

- Judge không có động lực tiền bạc để phán đúng, chỉ có động lực có mặt.
- **Một người nhiều ví (Sybil).** Vé chia đều theo ví, không theo người. Cọc theo giá trị buộc
  mỗi ví phải khóa vốn tỉ lệ với số tiền đang xét, nhưng vốn đó được trả lại nguyên vẹn nếu ví
  có reveal: nó nâng lượng vốn cần có, không làm tấn công tốn tiền. Ai nắm phần lớn số ví đủ
  điều kiện *và có nhận ghế* thì nắm tòa. Creator chỉ bị loại theo ví đã dùng để tạo campaign
  và để góp.
- **Judge phải chủ động nhận ghế.** Ví tốt không nhận ghế thì ghế về tay ví khác. Tòa chỉ
  trung thực khi đủ Judge trung thực theo dõi và nhận ghế trong `drawWindow`.
- **Hạt giống là hash của block.** Người gọi không tính trước hay chọn lại được, nhưng bên tạo
  block (validator) có thể ảnh hưởng. Trên Arc, validator là các tổ chức được cấp phép.
- **Hạt giống phải được ghi lại kịp.** EVM nhớ hash của 256 block; chain có EIP-2935 (Arc có)
  nhớ khoảng 8.000 block, trên Arc là chừng 70 phút. Quá hạn đó mà chưa ai gọi `fixSeed` thì
  tòa vô hiệu. Giao diện nhắc chốt ngay sau khi nộp bằng chứng.
- Sau khi hạt giống được ghi, ai cũng tính được vé của mọi ví, tức biết trước ai có thể ngồi
  tòa trước khi họ bỏ phiếu.
- Hash chứng minh chuỗi bằng chứng không đổi; không chứng minh nội dung đúng, và không bảo đảm
  đường dẫn trong đó còn sống.
- Ba Judge thông đồng không reveal thì cả ba mất cọc nhưng tòa vô hiệu; hai lần như vậy làm
  campaign hoàn tiền. Tấn công này tốn sáu lần mức cọc của vụ đó.
- Khi milestone kết thúc bằng FAIL, phí của các tòa đã xét trừ vào phần hoàn cho backer.
- **Kháng cáo chỉ có ích khi bên thua tự biết mình đúng hay sai.** Tiền cược `3 f_i` nhằm làm
  cho người biết mình sai không kháng cáo; mức đó có đủ hay không thì chưa đo (G3, phát hiện 3).
- **Hai tòa xem cùng một bằng chứng.** Nếu bằng chứng gây hiểu lầm thì tòa kháng cáo có thể sai
  theo đúng cách tòa đầu đã sai (G3, phát hiện 4).
- **Kháng cáo làm chậm.** Mỗi phán quyết chờ thêm `appealWindow`; một backer góp rất ít có thể
  kháng cáo mọi phán quyết PASS, mỗi lần trả `3 f_i` và làm creator chậm thêm một vòng tòa. Mỗi
  bản nộp chỉ bị làm chậm như vậy một lần.
- **Không ai kháng cáo thay backer.** Nếu mọi backer đều là ví của creator thì một phán quyết
  PASS sai không bị ai phản đối; khi đó cũng không có tiền của người ngoài bị mất.
- Judge của tòa đầu không bị phạt khi phán quyết của họ bị tòa kháng cáo đảo ngược: không phân
  biệt được sai trung thực với sai cố ý.
