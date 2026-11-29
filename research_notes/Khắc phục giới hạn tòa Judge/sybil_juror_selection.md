# Chống Sybil khi chọn bồi thẩm/hội đồng không cần cấp phép cho giải quyết tranh chấp on-chain (trạng thái tháng 11/2026)

Quy ước đọc: **[đã mở trang]** = tôi đã tải và đọc trang nguồn trong phiên này; **[snippet]** = chỉ thấy qua đoạn trích của công cụ tìm kiếm, chưa mở toàn văn; **[RPC]** = tôi đọc trực tiếp từ RPC công khai của Arc mainnet ngày 2026-11-29; **[tự tính]** = số tôi tự tính từ công thức đã có nguồn. Câu trích nguyên văn giữ tiếng Anh. "Hệ thống đang xét" = escrow gây quỹ theo mốc, tòa 3 Judge, 1 ví = 1 vé, stake mỗi ghế = max(sàn, 5% ngân sách mốc), stake hoàn lại đủ trừ khi không reveal.

---

## 1. Bốc thăm theo trọng số stake (kiểu Kleros) so với một-ví-một-vé: tính bất biến khi chia tách (split-invariance)

### Takeaway
Tài liệu nhất quán: chỉ có trọng số **tuyến tính theo vốn** là trung tính với Sybil; mọi quy tắc lõm (căn bậc hai, trần mỗi ví, một-ví-một-vé) đều bị chia ví khai thác và, dưới chiến lược tối ưu của kẻ tấn công, tự sụp về tuyến tính, đồng thời làm thiệt người trung thực không chia ví. Muốn vừa trung tính Sybil vừa chống cá voi thì các hệ thống đều phải thêm một nguồn khan hiếm thứ hai ngoài vốn (danh tính người thật, thời gian khóa) chứ không thể chỉ đổi hàm trọng số.

### Cited Findings
- Algorand nêu lập luận hình thức gọn nhất: mỗi đơn vị tiền là một "sub-user" được chọn độc lập với xác suất p = τ/W, số sub-user trúng theo phân phối nhị thức, và "Since B(k1;n1,p) + B(k2;n2,p) = B(k1 + k2;n1 + n2,p), splitting a user's weight (currency) among Sybils does not affect the number of selected sub-users under his/her control." **[đã mở trang, trích từ PDF]** — [Gilad et al., Algorand, SOSP 2017](https://people.csail.mit.edu/nickolai/papers/gilad-algorand.pdf)
- Cùng bài: "It is important that sortition selects users in proportion to their weight; otherwise, sortition would not defend against Sybil attacks." **[đã mở trang]** — [Gilad et al. 2017](https://people.csail.mit.edu/nickolai/papers/gilad-algorand.pdf)
- Kleros (William George, 15/01/2024) giải thích vì sao Kleros 1.0 (2019) bốc thăm tỷ lệ với PNK stake: "Without blockchain-based identity tools, basically any other rule to draw jurors would be exploitable by Sybil attacks", vì người muốn thao túng "could split their PNK up over many addresses". Bài này nêu rõ hai quy tắc thay thế bị bác: giới hạn mỗi địa chỉ một lần rút, và xác suất tăng dưới tuyến tính theo stake. **[đã mở trang]** — [Kleros blog: Research Topics in Kleros Juror Selection](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Kleros mô tả ngưỡng "51% attack": kẻ tấn công phải stake "more PNK than all of the other jurors in that court combined", khi đó theo luật số lớn sẽ thắng đa số ở vòng kháng cáo muộn. **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Xác suất được rút làm bồi thẩm ở Kleros tỷ lệ với số token stake (mô tả độc lập, 2023). **[snippet]** — [Kluwer Arbitration Blog, 17/07/2023](https://arbitrationblog.kluwerarbitration.com/2023/07/17/arbitration-tech-toolbox-the-rawlsian-veil-of-ignorance-and-blockchain-arbitration/)
- Kết quả bất khả thi mới nhất, do chính nhóm nghiên cứu của Circle công bố (Bennett, Vander Vos, Belenkiy, Le; arXiv 18/05/2026, v2 17/11/2026): không quy tắc bỏ phiếu nào chỉ dựa trên số dư ví có thể chống tài phiệt trên blockchain không cần cấp phép; hễ ví cỡ nào cũng cho quyền khác 0 thì kẻ chia ví đạt quyền tăng ít nhất tuyến tính theo lượng nắm giữ; với quy tắc lõm (dương, tăng, hữu hạn) chiến lược Sybil tối ưu cho quyền tiệm cận tuyến tính "regardless of the cost scheme". Mô hình có tính phí mỗi ví, phí bỏ phiếu, phí khởi tạo và **số dư tối thiểu mỗi ví**. **[đã mở trang abstract]** — [arXiv:2605.18990](https://arxiv.org/abs/2605.18990)
- Cùng bài, số đo: phát lại các đề xuất gần đây của 5 DAO (ENS, Compound, Uniswap, Arbitrum, ZKsync) cho hệ số khuếch đại Sybil 1.172× đến 4.039× dưới Quadratic Voting và trên 229.000× với các quy tắc lũy thừa dốc hơn. **[đã mở trang abstract]** — [arXiv:2605.18990](https://arxiv.org/abs/2605.18990)
- Bản blog của Circle (20/05/2026): "All voting mechanisms that rely solely on wallet size are plutocratic"; chiến lược tối ưu là chia đều thành các ví cùng cỡ; kết quả đúng "regardless of the average protocol fees or minimum wallet balances"; hệ quả cho người trung thực: "The concave mechanism that was supposed to protect them now hurts them." Bài không phân tích trần quyền biểu quyết và không đánh giá proof-of-personhood; chỉ liệt kê danh tính, khóa token theo thời gian và trọng số theo tuổi token như các công cụ còn lại. **[đã mở trang]** — [Circle Research blog](https://www.circle.com/blog/concave-is-the-new-linear-the-impossibility-of-anti-plutocratic-dao-governance)
- Lý thuyết cơ chế: trong khung Myerson, quy tắc phân bổ đơn điệu, đối xứng, không lãng phí duy nhất còn Sybil-proof là trao hết cho người trả giá cao nhất. **[snippet]** — [Pan et al., On Sybil-Proof Mechanisms, arXiv:2407.14485](https://arxiv.org/abs/2407.14485)
- Trò chơi bỏ phiếu có trọng số: chia trọng số ra nhiều danh tính giả làm thay đổi chỉ số quyền lực Shapley–Shubik/Banzhaf, và việc xác định có tồn tại cách chia có lợi hay không là NP-hard. **[snippet]** — [Aziz, Bachrach, Elkind, Paterson, False-Name Manipulations in Weighted Voting Games, arXiv:1401.3869](https://arxiv.org/abs/1401.3869)
- Cách Kleros dung hòa trung tính Sybil với chống cá voi: mô hình (H) giới hạn mỗi hồ sơ Proof of Humanity một lần rút mỗi vòng (rút không hoàn lại). Khi đó "this system would not be vulnerable to whale attacks at all" nếu PoH đứng vững; điều kiện an toàn xấp xỉ p/(1−u) < 0,5 (p = phần stake của kẻ tấn công, u = phần của cá voi trung thực bị loại sau khi đã trúng). Ví dụ trong bài: kẻ tấn công 45% stake, sau khi một cá voi 20% trúng và bị loại, tỷ lệ của kẻ tấn công lên 56%. Kết luận: "the defenses of the Proof-of-Personhood scheme and of using PNK staking against whale attacks complement each other", kẻ tấn công "would essentially need to break both". **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Cảnh báo đi kèm: nếu PoH bị phá và kẻ tấn công có nhiều hồ sơ, họ thực chất được rút "with replacement" trong khi người trung thực bị rút "without replacement". **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Thiết kế Kleros 2.0 cho phép mỗi vòng dùng một "dispute kit" khác nhau, ví dụ vòng đầu 1 người/1 phiếu dựa trên PoH, vòng kháng cáo 1 token/1 phiếu; có kit rút thăm yêu cầu vừa stake PNK vừa đăng ký PoH, mỗi hồ sơ tối đa một lần. Đây là mô tả ở giai đoạn thiết kế. **[snippet]** — [Kleros 2.0: Scaling from 1,000 to 1 Billion Cases](https://blog.kleros.io/towards-kleros-v2); [Kleros 2.0 integration walkthrough](https://blog.kleros.io/kleros-2-0-integration-crash-course)
- Vitalik Buterin (24/07/2023): mục tiêu lý tưởng của hệ đồ thị xã hội là giá danh tính tăng siêu tuyến tính, "N accounts for a cost of $N²"; kết luận chung "There is no ideal form of proof of personhood." **[đã mở trang]** — [What do I think about biometric proof of personhood?](https://vitalik.eth.limo/general/2023/07/24/biometric.html)

### Inferences
- Lập luận chuẩn (phương trình Cauchy): nếu xác suất trúng tỷ lệ với w(x) và phải bất biến với mọi cách chia x = x1 + x2 thì w(x1 + x2) = w(x1) + w(x2); cùng với tính đơn điệu suy ra w(x) = c·x. Hàm dưới cộng tính (lõm, có trần) thưởng cho chia ví; hàm trên cộng tính (lồi) thưởng cho gộp vốn. Đây là suy luận của tôi, khớp với tính cộng của phân phối nhị thức trong Algorand và định lý của Bennett et al.
- Quy tắc của hệ thống đang xét là hàm bậc thang w(x) = 1 nếu x ≥ s, ngược lại 0. Nó thuộc đúng lớp "trần mỗi ví" mà Kleros và Circle Research đã chỉ ra là bị chia tách khai thác: kẻ tấn công đặt đúng s vào mỗi ví và đạt trọng số ⌊vốn/s⌋, tuyến tính theo vốn. Quy tắc "chống cá voi" vì vậy chỉ ràng buộc cá voi trung thực, không ràng buộc cá voi ác ý.
- Hiệu ứng 45% → 56% của Kleros áp dụng nguyên xi: phần stake trung thực vượt quá s không sinh thêm vé nên bị "lãng phí", khiến tỷ lệ vé của kẻ tấn công cao hơn tỷ lệ vốn của họ.
- Bài của Circle Research có mô hình "minimum-balance requirements" nên bao trùm trực tiếp trường hợp vé có stake tối thiểu cố định; đây là nguồn nên trích khi giải thích cho người đọc vì sao một-ví-một-vé không phải là chống cá voi.

### Gaps
- Chưa mở toàn văn arXiv:2605.18990 để chép số hiệu và phát biểu chính xác của các định lý; mới có abstract và blog.
- Chưa mở toàn văn Pan et al. và Aziz et al.; các phát biểu trên lấy từ đoạn trích tìm kiếm.
- Chưa tìm được đoạn trong white paper/yellow paper của Kleros nói trực tiếp về chia token ra nhiều địa chỉ (file PDF không đọc được qua công cụ); lập luận Sybil của Kleros ở trên lấy từ bài blog nghiên cứu 2024.
- Không tìm thấy bài nào chứng minh tồn tại quy tắc chỉ dựa vào số dư ví mà vừa phi tuyến vừa split-proof; kết quả tìm được đều theo hướng bất khả thi.

---

## 2. Vé có stake khóa cố định có "tuyến tính theo vốn" không? Cái gì quyết định chi phí tấn công; xác suất kẻ có tỷ lệ a chiếm đa số hội đồng n ghế

### Takeaway
Có: một-ví-một-vé với stake cố định s mỗi vé là tuyến tính theo vốn đối với kẻ tấn công tối ưu (giống validator 32 ETH), nên vấn đề không nằm ở "Sybil" mà ở chỗ (i) hội đồng 3 ghế có phương sai rất lớn, (ii) vốn chỉ bị khóa chứ không bị rủi ro vì không có slashing cho phán quyết sai. Các giao thức lấy mẫu hội đồng xử lý đúng bài toán này bằng hội đồng lớn (128 đến 10.000 ghế) hoặc bằng kháng cáo leo thang; với n = 3, kẻ nắm 20% số vé thắng đa số 10,4% số vụ.

### Cited Findings
- Công thức chuẩn (Ethereum): xác suất hội đồng n người chứa ít nhất k thành viên của kẻ tấn công có tỷ lệ p là đuôi nhị thức Σ_{i=k..n} C(n,i)·p^i·(1−p)^(n−i). Với p = 1/3, ngưỡng chiếm 2/3 và mục tiêu 2^-40, Vitalik tính n tối thiểu = 111; tác giả sách tính lại "in fact, 109 members is sufficient"; giao thức dùng 128 ("the next higher power of two"). Kiểm chứng trong sách: probge(128, 86, 1/3) = 5,55e-15; probge(109, 73, 1/3) < 2^-40 đúng, probge(108, 72, 1/3) < 2^-40 sai. **[đã mở trang; tôi chạy lại và ra đúng 5,5516e-15]** — [Upgrading Ethereum (eth2book), Committees](https://eth2book.info/latest/part2/building_blocks/committees/)
- Algorand: giả định h = 80% tiền thuộc người trung thực; "at h = 80%, τstep = 2,000 can ensure that these constraints hold with probability 1−5×10^-9 (using Tstep = 0.685)"; hội đồng cuối τfinal = 10.000 với Tfinal = 0,74; "as h approaches 2/3, the committee size grows quickly". Bảng tham số (Figure 4): h 80%, τstep 2.000, Tstep 68,5%, τfinal 10.000, Tfinal 74%. **[đã mở trang, trích từ PDF]** — [Gilad et al. 2017](https://people.csail.mit.edu/nickolai/papers/gilad-algorand.pdf)
- Algorand diễn giải ngưỡng: "h = 80% means that an adversary would need to control 20% of Algorand's currency in order to create a fork." **[đã mở trang]** — [Gilad et al. 2017](https://people.csail.mit.edu/nickolai/papers/gilad-algorand.pdf)
- Kleros: an toàn không đến từ vòng đầu mà từ kháng cáo; kẻ tấn công cần hơn 50% stake của tòa để thắng vòng kháng cáo muộn theo luật số lớn. **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Thiết kế mới nhất cùng họ (Accord trên Solana, arXiv 14/10/2026): hội đồng rút ngẫu nhiên theo trọng số stake, commit-reveal, người bỏ phiếu ngược phán quyết cuối mất stake, và kháng cáo "grow the panel stepwise from 3 to 31 jurors" để tăng chi phí giữ một phán quyết bị chiếm. **[đã mở trang abstract]** — [arXiv:2610.20666](https://arxiv.org/abs/2610.20666)
- UMA định nghĩa chi phí tấn công theo vốn: "Cost of Corruption is the cost to buy control of 51% of the UMA tokens", và yêu cầu CoC > PfC (Profit from Corruption = tổng PfC của mọi hợp đồng đăng ký với DVM). **[snippet]** — [UMA docs: tokenomics](https://contracts.docs.umaproject.org/uma-tokenholders/uma-tokenomics)
- Bảng xác suất kẻ có tỷ lệ vé a chiếm **đa số** hội đồng n ghế (rút độc lập, nhị thức). **[tự tính]** từ công thức trên — [eth2book, Committees](https://eth2book.info/latest/part2/building_blocks/committees/)

| a \ n | 3 | 5 | 7 | 9 | 15 | 31 | 101 |
|---|---|---|---|---|---|---|---|
| 5% | 0,73% | 0,12% | 0,019% | 0,0033% | 1,8e-7 | 2,2e-13 | 7,2e-39 |
| 10% | 2,8% | 0,86% | 0,27% | 0,089% | 0,0034% | 6,9e-9 | 1,2e-24 |
| 20% | 10,4% | 5,8% | 3,3% | 2,0% | 0,42% | 0,0088% | 8,4e-12 |
| 25% | 15,6% | 10,4% | 7,1% | 4,9% | 1,7% | 0,13% | 3,3e-8 |
| 30% | 21,6% | 16,3% | 12,6% | 9,9% | 5,0% | 0,95% | 0,0013% |
| 33,3% | 25,9% | 21,0% | 17,3% | 14,5% | 8,8% | 2,7% | 0,027% |
| 40% | 35,2% | 31,7% | 29,0% | 26,7% | 21,3% | 12,8% | 2,1% |
| 45% | 42,5% | 40,7% | 39,2% | 37,9% | 34,7% | 28,7% | 15,6% |
| 50% | 50% | 50% | 50% | 50% | 50% | 50% | 50% |
| 60% | 64,8% | 68,3% | 71,0% | 73,3% | 78,7% | 87,2% | 97,9% |

- Với n = 3 công thức rút gọn là P = 3a² − 2a³; P(chiếm cả 3 ghế) = a³ (a = 20% → 0,8%; 33,3% → 3,7%; 50% → 12,5%); P(có ít nhất 1 ghế) = 1 − (1−a)³ (a = 10% → 27,1%; 20% → 48,8%). **[tự tính]** — [eth2book, Committees](https://eth2book.info/latest/part2/building_blocks/committees/)
- Tỷ lệ a tối đa để xác suất bị chiếm đa số không vượt mục tiêu **[tự tính]** — [eth2book, Committees](https://eth2book.info/latest/part2/building_blocks/committees/)

| n | P ≤ 1% | P ≤ 10% |
|---|---|---|
| 3 | a ≤ 5,9% | a ≤ 19,6% |
| 5 | a ≤ 10,6% | a ≤ 24,7% |
| 7 | a ≤ 14,2% | a ≤ 27,9% |
| 9 | a ≤ 17,1% | a ≤ 30,1% |
| 15 | a ≤ 22,9% | a ≤ 34,2% |
| 31 | a ≤ 30,1% | a ≤ 38,7% |

- Rút không hoàn lại (mỗi ví tối đa một ghế, đúng như hệ thống đang xét) cho kết quả gần như nhị thức: 20 ví trung thực + 5 ví Sybil → 9,1% (nhị thức 10,4%); 20 + 10 → 25,1% (25,9%); 20 + 20 → 50%; 20 + 40 → 74,5% (74,1%); 100 + 25 → 10,2% (10,4%). **[tự tính, siêu bội]** — [eth2book, Committees](https://eth2book.info/latest/part2/building_blocks/committees/)

### Inferences
- "Tuyến tính theo vốn" đúng với kẻ tấn công: số vé = ⌊vốn / s⌋. Nhưng mẫu số không phải tổng stake trung thực mà là **số ví trung thực thực sự claim trong cửa sổ 1 ngày** nhân s. Tỷ lệ hiệu dụng a = S / (S + ρ·H), với ρ là tỷ lệ Judge trung thực đủ điều kiện và có claim. Kẻ tấn công luôn claim (ρ = 1), nên tỷ lệ tham gia thấp của phía trung thực trực tiếp làm tăng a.
- Vì s = max(sàn, 5% ngân sách mốc) tăng theo giá trị vụ, số ví trung thực đủ điều kiện giảm đúng ở các vụ giá trị lớn, nơi phần thưởng tấn công cao nhất. Đây là điểm yếu cấu trúc, tách biệt với bài toán Sybil.
- Vốn cần để có 50% cơ hội chiếm đa số: S = H ví, khóa H × 5% × B (B = ngân sách mốc). H = 10 → khóa 0,5B; H = 20 → 1,0B; H = 100 → 5B. Vì stake hoàn lại đủ, chi phí thật chỉ là chi phí cơ hội: khóa 1,0B trong 7 ngày ở 5%/năm ≈ 0,1% của B, so với kỳ vọng thu 0,5B. Tuyến tính theo vốn mà không có vốn chịu rủi ro thì gần như không răn đe.
- Ba đòn bẩy quyết định chi phí tấn công, theo thứ tự hiệu lực: (1) phần vốn bị phạt khi phán quyết bị lật (slashing có điều kiện, cần một tầng kháng cáo để biết phán quyết nào là sai); (2) tỷ lệ vốn của kẻ tấn công trên stake trung thực thực sự tham gia; (3) thời gian khóa. Kleros, UMA và Accord đều dựa chủ yếu vào (1) kết hợp kháng cáo; Algorand và Ethereum dựa vào (2) kết hợp hội đồng rất lớn.
- Hội đồng 3 ghế không có kháng cáo tương đương "vòng đầu của Kleros và dừng ở đó". Ngay cả với stake-weighted sortition hoàn hảo, a = 20% vẫn thắng 10,4% số vụ; đổi quy tắc bốc thăm không sửa được điều này, chỉ có tăng n hoặc thêm leo thang mới sửa được.
- Kẻ hưởng lợi tự nhiên từ PASS sai là creator, nên mô hình đe dọa thực tế là "creator gian lận kiêm chủ đàn ví Judge"; họ có thể lặp lại qua nhiều chiến dịch và mỗi lần thắng với xác suất 3a² − 2a³.

### Gaps
- Quy tắc kháng cáo của Kleros (số bồi thẩm 2n+1 mỗi vòng, phí kháng cáo, tham số phạt token của bồi thẩm bỏ phiếu lệch) tôi nhớ từ white paper nhưng **không mở lại được nguồn trong phiên này**; cần xác minh tại https://kleros.io/whitepaper.pdf và https://kleros.io/yellowpaper.pdf trước khi trích số.
- Ethereum trước Pectra giới hạn effective balance 32 ETH mỗi validator (cá voi chạy nhiều validator, tức đúng mô hình "vé cố định") và EIP-7251 nâng trần lên 2.048 ETH: kiến thức nền, chưa mở lại nguồn trong phiên này.
- Toàn văn bài Accord (bảng xác suất chiếm hội đồng, so sánh với Kleros) chưa đọc; mới có abstract.
- Không tìm thấy phân tích công khai nào về hội đồng đúng 3 ghế không kháng cáo với stake hoàn lại đủ; bảng trên là tính toán của tôi.

---

## 3. Proof-of-personhood / người thật duy nhất tính đến 2026, và khả năng dùng trên Arc

### Takeaway
Trong các hệ PoP, chỉ **World ID** có hợp đồng verifier chính thức trên Arc mainnet tính đến 29/11/2026 (tôi xác nhận bằng cả tài liệu của World lẫn đọc RPC); EAS, Human Passport, Coinbase Verifications, Proof of Humanity v2 và Self đều không có trên Arc. Một hợp đồng bất biến có thể gọi verifier này mà không trao quyền admin cho ai trong dự án, nhưng sẽ phụ thuộc vào một bên thứ ba có quyền nâng cấp proxy và vào chuỗi cấp phát Orb; PoP cũng chỉ biến "ví miễn phí" thành "danh tính giá vài chục đô", không chặn được mua bán hay cho thuê danh tính.

### Cited Findings

**Arc (nền triển khai)**
- Arc mainnet mở công khai ngày 16/09/2026; validator sáng lập gồm BlackRock, Visa (và Mastercard theo đoạn trích); đồng thuận hiện là proof-of-authority, dự kiến chuyển sang proof-of-stake năm 2027. **[snippet]** — [The Block, 16/09/2026](https://www.theblock.co/news/ecosystems/2026-09-16-circle-launches-arc-mainnet-blackrock-and-visa-among-validators-mints-10-billion-arc-tokens-415250)
- Tài liệu Arc: đồng thuận Malachite (Tendermint BFT), "a permissioned validator set", "Proof-of-Authority validator set composed of regulated institutions", "Deterministic finality in under one second, with no reorganization risk"; Arc Privacy Sector và Stablecoin Services ghi "Planned". Trang không mô tả mô-đun danh tính nào. **[đã mở trang]** — [Arc docs: system overview](https://docs.arc.io/arc/concepts/system-overview.md)
- Khác biệt EVM trên Arc: `PREVRANDAO` "Always returns 0" (không có ngẫu nhiên on-chain, tài liệu khuyên dùng oracle/VRF); hợp đồng lịch sử block hash EIP-2935 hoạt động; "A value transfer to or from a blocklisted address reverts"; timestamp không giảm nhưng không tăng nghiêm ngặt; USDC native 18 chữ số thập phân, giao diện ERC-20 6 chữ số. Trang không nói ai có quyền đưa địa chỉ vào blocklist. **[đã mở trang]** — [Arc docs: EVM differences](https://docs.arc.io/arc/references/evm-differences.md)
- Danh sách địa chỉ hợp đồng chính thức của Arc có: USDC, EURC, USYC, CCTP V2 (domain 26), Gateway, StableFX, Permit2, Multicall3, CREATE2 factory, và các registry ERC-8004 cho AI agent (IdentityRegistry `0x8004A169FB4a3325136EB29fA0ceB6D2e539a432`, ReputationRegistry, ValidationRegistry). **Không có** EAS, World ID, Human Passport, và không có VRF/oracle ngẫu nhiên nào. **[đã mở trang]** — [Arc docs: contract addresses](https://docs.arc.io/arc/references/contract-addresses.md)
- Socure công bố tích hợp RiskOS với Arc ngày 25/09/2026: xác minh giấy tờ, KYC/KYB sinh trắc, bắt đầu từ người dùng đi qua Arc Onramp. Bài không nói kết quả có được ghi on-chain thành attestation để hợp đồng đọc hay không; "reusable identity" chỉ được nêu như một hướng khả dĩ. **[đã mở trang]** — [Biometric Update, 01/10/2026](https://www.biometricupdate.com/202610/arcs-socure-integration-pushes-identity-deeper-into-crypto-infrastructure)
- Chain ID Arc mainnet = 5042 (RPC trả `0x13b2`). **[RPC]** — [rpc.mainnet.arc.io](https://rpc.mainnet.arc.io)

**World ID**
- Tài liệu chính thức về xác minh on-chain liệt kê `WorldIDVerifier` (World ID 4.0): Production trên World Chain `0x00000000009E00F9FE82CfeeBB4556686da094d7` và **Production trên Arc `0x304E14e4dC0508C0927e3b307a2C18422C07E394`**. dApp gọi `verify(...)`; hợp đồng của dApp phải tự "store used nullifiers to enforce one-human-one-action semantics". Đầu vào gồm `rpId`, `action`, `signalHash`, `nullifier`, `issuerSchemaId`, `expiresAtMin`. Tài liệu ghi verifier "is deployed ... as an upgradeable proxy" và khuyên dApp cũng nên đặt sau proxy nâng cấp được. **[đã mở trang, hai lần]** — [World docs: On-chain verification](https://docs.world.org/world-id/id/on-chain)
- Kiểm tra trực tiếp trên Arc mainnet tại block 33.729.717: địa chỉ `0x304E…E394` có bytecode của một proxy ERC-1967; slot implementation trỏ tới `0x2ddef03a67f1dbd7de4151f5f8be5b278a879f37`; implementation trả `proxiableUUID` (kiểu UUPS); `owner()` = `0x6348a4a4df173f68eb28a452ca6c13493e447af1`; slot admin ERC-1967 bằng 0. **[RPC]** — [rpc.mainnet.arc.io](https://rpc.mainnet.arc.io)
- World ID 3.0 (cũ): Identity Manager chỉ ở Ethereum, do "signup sequencers" của Worldcoin gọi; mỗi chuỗi bắc cầu có một State Bridge trên Ethereum đẩy Merkle root sang; `WorldIDRouter` có trên World Chain, Ethereum, Optimism, Polygon, Base. Arc không nằm trong danh sách 3.0. **[đã mở trang]** — [World docs: contract deployments](https://docs.world.org/world-id/reference/contract-deployments)
- World ID 4.0: nullifier dùng một lần, có thêm "session proofs"; IDKit 4.x bắt buộc `rp_context` (có trường `signature`); hướng dẫn yêu cầu "Register or upgrade your app in the Developer Portal". **[đã mở trang]** — [World docs: 4.0 migration](https://docs.world.org/world-id/4-0-migration)
- Quy mô: hơn 18 triệu người có Proof of Human (10/2026); Axios (17/04/2026) ghi khoảng 17,9 triệu. Một đoạn trích khác ghi "over 27 million" (không rõ định nghĩa) và một báo cáo tháng 7/2026 ghi khoảng 39 triệu người dùng trong đó 18 triệu xác minh bằng Orb. Các con số không cùng định nghĩa. **[snippet]** — [Biometric Update, 10/2026](https://www.biometricupdate.com/202610/world-brings-biometric-proof-of-human-to-banking-and-ai-agents); [Axios, 17/04/2026](https://www.axios.com/2026/04/17/worldcoin-zoom-shopify-retail-partnership)
- Thất bại đã ghi nhận: năm 2023 có báo cáo mua bán xác minh với giá "$30 or less", nguồn từ Campuchia và châu Phi; Worldcoin nói vấn đề là World ID đã xác minh bị bán lại và họ phát hiện "several hundred cases"; năm 2026 tiếp tục có báo cáo chợ đen tài khoản đã xác minh. Nguồn gốc là báo chí, không phải dữ liệu giao dịch đã kiểm chứng. **[snippet]** — [The Block, 05/2023](https://www.theblock.co/post/231433/worldcoin-iris-black-market); [CryptoSlate](https://cryptoslate.com/worldcoin-biometric-verification-faces-privacy-concerns-as-black-market-for-iris-scans-emerges/); [Biometric Update, 05/2023](https://www.biometricupdate.com/202305/worldcoin-may-have-a-biometric-data-black-market-problem)
- Rủi ro cấu trúc theo Vitalik: Tools for Humanity "is the only organization that is making Orbs"; "the Worldcoin Foundation still has the ability to insert a backdoor into the system"; "Renting out your ID is not prevented by re-registration"; "hiring real low-wage workers to sign up on your behalf is quite cheap and easy"; sinh trắc phần cứng phổ thông "may only work for another 1-2 years" (viết năm 2023). **[đã mở trang]** — [Vitalik, 24/07/2023](https://vitalik.eth.limo/general/2023/07/24/biometric.html)

**Các hệ khác**
- Proof of Humanity v2: chạy trên Ethereum mainnet và Gnosis, mỗi chuỗi một registry, tích hợp bên ngoài đọc qua hợp đồng proxy cross-chain; hồ sơ là duy nhất xuyên chuỗi và chỉ hoạt động trên một chuỗi tại một thời điểm; tranh chấp do Kleros xử. Không có trên Arc. Bản zkPoH đang phát triển (cập nhật 09/2025). **[snippet]** — [PoH v2 contracts](https://github.com/Proof-Of-Humanity/proof-of-humanity-v2-contracts); [Kleros PoH 2.0 FAQ](https://docs.kleros.io/products/proof-of-humanity/poh-faq/proof-of-humanity-2.0-launch-faq); [Kleros dev update 09/2025](https://blog.kleros.io/kleros-development-update-september-2025)
- Human Passport (trước là Gitcoin Passport): hợp đồng Decoder có trên Arbitrum, Base, Linea, Optimism, Scroll, Shape, ZkSync Era (và testnet tương ứng); `isHuman()` đúng khi điểm vượt ngưỡng "currently set to 20"; người dùng trả phí mint 2 USD; resolver chỉ nhận dữ liệu từ "a trusted Attester". Arc không có. **[đã mở trang]** — [Human Passport docs: contract reference](https://docs.passport.human.tech/building-with-passport/smart-contracts/contract-reference)
- Human Passport đã gỡ Stamp BrightID trong đợt cân lại trọng số tháng 1/2026. **[snippet]** — [Passport support](https://support.passport.human.tech/stamps/how-to-verify/brightid-stamp)
- BrightID: trang Aura vẫn giới thiệu là đang chạy (xác minh do các "Aura players" thực hiện), nhưng tôi không tìm được thông báo trạng thái chính thức nào của năm 2026. **[snippet]** — [Aura](https://aura.brightid.org/); [Aura gitbook](https://brightid.gitbook.io/aura)
- Civic Pass đã ngừng: CAPTCHA và xác minh danh tính dừng 01/07/2025, tính năng uniqueness/liveness dừng 31/07/2025. **[snippet]** — [Civic: An update on Civic Pass](https://www.civic.com/news/an-update-on-civic-pass)
- Coinbase Verifications: attestation phát hành trên Base bằng EAS; trang trợ giúp ghi xác minh on-chain chỉ có trên Base. Bên chứng thực là Coinbase. **[snippet]** — [Coinbase docs](https://docs.cdp.coinbase.com/verifications/introduction/attestations); [Coinbase help](https://help.coinbase.com/en/coinbase/getting-started/verify-my-account/onchain-verification)
- EAS: README liệt kê 15 mainnet (Ethereum, Optimism, Base, Arbitrum One, Arbitrum Nova, Polygon, Scroll, zkSync, Celo, Telos, Soneium, Ink, Unichain, Blast, Linea); Arc không có. EAS "allows anyone to register a schema". **[đã mở trang]** — [eas-contracts README](https://raw.githubusercontent.com/ethereum-attestation-service/eas-contracts/master/README.md)
- Self (trước là OpenPassport): chứng minh ZK từ chip NFC của hộ chiếu, registry và IdentityVerificationHub V2 trên Celo; báo cáo kiểm toán zkSecurity ghi active authentication chưa được hỗ trợ và bảo mật giả định bên cấp (nhà nước) trung thực; năm 2025 hỗ trợ hộ chiếu 129 nước cùng thẻ căn cước của 27 nước EU và một số nước khác, có nêu Việt Nam. **[snippet]** — [zkSecurity audit of Self](https://reports.zksecurity.xyz/reports/celo-self-audit/); [Biometric Update, 07/2025](https://www.biometricupdate.com/202507/google-cloud-partners-with-zkp-identity-verification-protocol-self); [Celo docs](https://docs.celo.org/build-on-celo/build-with-self)
- ZKPassport: SDK cung cấp thông tin verifier on-chain cho mạng EVM, nguồn tìm được chỉ nêu verifier trên Ethereum Sepolia; bài của Safe Research so sánh ZKPassport, Rarimo, Self, Privado ID và nêu khác biệt giữa "personhood" và "identity", rủi ro replay và giới hạn thiết bị. **[snippet]** — [Safe Research: ZK passport, where are we now](https://safefoundation.org/blog/safe-research-zk-passport-where-are-we-now)
- Tổng quan học thuật về các hệ PoP dạng chủ quan (đồ thị xã hội, bảo lãnh có đặt cọc, Kleros làm tầng phân xử trùng lặp). **[snippet]** — [Who Watches the Watchmen?, arXiv:2008.05300](https://arxiv.org/abs/2008.05300)

### Inferences
- Bảng khả năng triển khai trên Arc, tháng 11/2026 (tổng hợp của tôi từ các nguồn trên):

| Hệ | Có trên Arc? | Phụ thuộc nếu hợp đồng bất biến gọi tới | Ai kiểm soát |
|---|---|---|---|
| World ID 4.0 | Có, verifier production | Proxy UUPS nâng cấp được; cấp phát qua Orb; đăng ký RP ở Developer Portal | Owner `0x6348…7af1` (chưa rõ là multisig hay EOA); Tools for Humanity / World Foundation |
| Proof of Humanity v2 | Không | Cần cầu nối trạng thái từ Ethereum/Gnosis | Kleros + PoH DAO; người vận hành cầu |
| Human Passport | Không | Attester tin cậy ghi điểm, bộ chấm điểm off-chain | Nhóm Passport (human.tech) |
| Coinbase Verifications | Không (chỉ Base) | Attester là Coinbase, cần EAS | Coinbase |
| EAS | Không | Ai cũng tự triển khai được, nhưng vẫn cần một attester đáng tin | Người triển khai + attester |
| Self / ZKPassport | Không thấy | Verifier ZK + registry gốc chứng chỉ quốc gia phải có người cập nhật | Nhóm giao thức; nhà nước cấp hộ chiếu |
| BrightID / Aura | Không | Node xác minh + cầu nối | Cộng đồng BrightID; trạng thái 2026 không rõ |
| Civic Pass | Đã ngừng 07/2025 | Không còn | Không còn |
| Socure trên Arc | Có, nhưng là KYC tại onramp | Không thấy giao diện on-chain | Socure / Circle |

- "Dùng không cần tin ai" phải tách hai nghĩa. (a) Không ai trong dự án có quyền admin: đạt được, vì hợp đồng bất biến chỉ cần ghi cứng địa chỉ verifier. (b) Không phụ thuộc bên ngoài: không đạt. Owner của proxy World ID có thể nâng cấp logic verifier; nếu verifier bị đổi hoặc ngừng, tòa hoặc bị chiếm (verifier luôn trả đúng) hoặc bị đóng băng (verifier luôn revert). Thiết kế nào dùng PoP cũng cần quyết định trước hành vi khi phụ thuộc này hỏng.
- World ID 4.0 có vẻ cần một khóa ký của RP cho mỗi yêu cầu chứng minh (`rp_context.signature`) và một lần đăng ký ở Developer Portal. Nếu đúng, điều này mâu thuẫn với ràng buộc "không có máy chủ do đội vận hành", trừ khi khóa RP được công khai trong front-end (khi đó ai cũng yêu cầu được chứng minh, có thể chấp nhận được với hệ không cần cấp phép). Đây là điểm phải kiểm chứng bằng thử nghiệm trước khi cam kết thiết kế.
- PoP đổi bài toán từ "số ví" sang "số người sẵn sàng bán hoặc cho thuê danh tính". Với giá chợ đen từng được báo ở mức khoảng 30 USD mỗi danh tính, PoP nâng chi phí Sybil đáng kể cho vụ nhỏ (stake sàn thấp) nhưng không đáng kể cho vụ lớn. Kết luận của Kleros hợp lý cho hệ thống đang xét: PoP và stake bổ sung cho nhau, kẻ tấn công phải phá cả hai.
- Hệ dựa trên hộ chiếu (Self, ZKPassport) có lỗ hổng riêng: người có nhiều quốc tịch có nhiều danh tính, hộ chiếu có thể mượn, và nhà nước cấp có thể tạo danh tính tùy ý (kiểm toán ghi rõ giả định bên cấp trung thực).
- Hạ tầng của Arc ảnh hưởng tới chọn Judge ngoài chuyện PoP: `PREVRANDAO` bằng 0 và không có VRF chính thức nghĩa là seed chỉ có thể dựa vào block hash do validator được cấp phép tạo ra; blocklist ở tầng giao thức nghĩa là hoàn stake cho một ví bị chặn sẽ revert, nên cần mẫu rút tiền kiểu pull.

### Gaps
- Không tìm thấy thông báo chính thức nào (World hoặc Circle) về việc World ID lên Arc; bằng chứng chỉ gồm một dòng trong bảng địa chỉ của tài liệu World và kết quả đọc RPC. Chưa xác minh: Merkle root/trạng thái trên Arc được cập nhật bằng cơ chế nào và ai chuyển tiếp; owner `0x6348…7af1` là gì; có credential nào ngoài Orb được chấp nhận on-chain hay không; cách sinh nullifier trong 4.0 (có mạng OPRF hay không, ai vận hành).
- Chưa xác minh World ID 4.0 có dùng được hoàn toàn không cần backend hay không.
- Số người đăng ký Proof of Humanity v2 hiện tại, các vụ tấn công deepfake và tỷ lệ hồ sơ bị gỡ: không tìm được nguồn (hai trang hướng dẫn tích hợp của Kleros trả 404).
- Danh sách chuỗi và địa chỉ verifier mainnet của ZKPassport và Self năm 2026: chưa xác minh (trang deployed-contracts của Self trả 404; nguồn bên thứ ba đưa các địa chỉ hub khác nhau).
- Tài liệu Arc không nói ai kiểm soát blocklist và không nói rõ triển khai hợp đồng có hoàn toàn không cần cấp phép hay không.
- Không tìm thấy sản phẩm danh tính/credential nào của Circle dành cho người dùng cuối trên Arc mà hợp đồng có thể đọc; ERC-8004 trên Arc là danh tính cho AI agent, không phải chứng minh người thật.
- Thời điểm ra World ID 4.0 mâu thuẫn giữa các nguồn (thông cáo 17/04/2026 so với bài "full-stack Proof of Human" khoảng giữa tháng 10/2026); chưa mở bài gốc để phân định.

---

## 4. Uy tín / thâm niên: tuổi stake, bậc theo thành tích, tòa con có stake tối thiểu, uy tín không chuyển nhượng

### Takeaway
Không tìm thấy bằng chứng đo lường nào cho thấy uy tín hay thâm niên on-chain tự nó chặn được Sybil trong tòa phi tập trung; tài liệu chỉ ủng hộ mục tiêu yếu hơn là "giới hạn lợi ích của Sybil", còn dữ liệu airdrop và quadratic funding cho thấy lịch sử hoạt động on-chain bị cày ở quy mô hàng trăm nghìn ví. Tuổi stake và khóa theo thời gian làm tăng chi phí tuyến tính (vốn × thời gian) chứ không đổi ai thắng.

### Cited Findings
- Kleros: không thể bê nguyên các hệ uy tín của nền tảng crowdsourcing web2, "one is prevented from using many of the existing reputation schemes that one might find in a web2 crowdsourcing platform", do dữ liệu danh tính hạn chế và môi trường đối kháng. **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Kleros phân tích trọng số theo soulbound token (mô hình SBT-CM): nếu kẻ tấn công làm hỏng k nguồn phát hành SBT thì tỷ lệ stake cần để tấn công thành công giảm dần: k = 1 → 0,397; k = 2 → 0,317; k = 3 → 0,250; k ≥ 4 → 1/(k+1). Mô hình còn vi phạm tính chất mong muốn: cơ hội được rút "will generally decrease if she obtains an additional, common SBT". Phát hành SBT "still a subject of study". **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Kleros nêu tòa yêu cầu SBT chuyên môn: chỉ người giữ SBT bắt buộc mới đủ điều kiện, mô hình an toàn giống mô hình (H) nhưng chỉ tính trên stake đủ tiêu chuẩn; kết hợp PoH + SBT cho "multi-layered resistance". **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- MeritRank (Nasrulin, Ishmaev, Pouwelse; 2022, sửa 04/2025): hệ uy tín phi tập trung khó đồng thời "generalizable, trustless, and Sybil-resistant"; "Instead of entirely preventing Sybil attacks", mục tiêu là "limit the benefits that attackers can gain"; dùng ba cơ chế suy giảm "transitivity decay, connectivity decay, and epoch decay"; thử trên dữ liệu MakerDAO. **[đã mở trang abstract]** — [arXiv:2207.09950](https://arxiv.org/abs/2207.09950)
- Circle Research liệt kê khóa token theo thời gian và trọng số theo tuổi token là công cụ còn lại của người thiết kế, nhưng không đánh giá hiệu quả. **[đã mở trang]** — [Circle Research blog](https://www.circle.com/blog/concave-is-the-new-linear-the-impossibility-of-anti-plutocratic-dao-governance)
- UMA DVM 2.0 dùng slashing trên số dư stake của người bỏ phiếu và thời gian chờ rút stake 7 ngày, được mô tả là lớp bảo vệ chống tấn công 51%. Nguồn bên thứ ba. **[snippet]** — [Anzen × UMA](https://anzen.substack.com/p/anzen-x-uma-increased-governance)
- Bằng chứng "lịch sử on-chain bị cày": LayerZero (05/2024) xác định 803.093 địa chỉ là Sybil tiềm năng, khoảng 13% trong khoảng 6 triệu địa chỉ, rút từ danh sách ban đầu khoảng 2 triệu; tới 100.000 địa chỉ tự khai. Optimism (2022) loại hơn 17.000 ví, bằng 6,83% số ví đủ điều kiện. **[snippet]** — [The Defiant: 800,000 potential Sybil addresses](https://thedefiant.io/layerzero-labs-identifies-800-000-potential-sybil-addresses-in-public-list); [The Block, 14/05/2024](https://www.theblock.co/news/ecosystems/2024-05-14-layerzero-labs-ceo-says-up-to-100000-addresses-have-self-reported-as-airdrop-sybils-294230); [The Defiant: LayerZero self-report](https://thedefiant.io/news/defi/layerzero-tells-sybil-farmers-to-out-themselves-or-face-airdrop-exclusion)

### Inferences
- Tuổi stake tối thiểu T biến chi phí của kẻ tấn công thành S × s × lãi suất × T, vẫn tuyến tính theo số ví. Tác dụng thật của nó là buộc kẻ tấn công cam kết vốn **trước khi biết vụ nào sẽ đến** và loại Sybil "đúng lúc". Quy tắc "stake phải có trước khi mở vụ" của hệ thống đang xét đã là dạng ngắn nhất của ý này; kéo dài lên vài tuần chỉ tăng chi phí theo hệ số thời gian, không tạo ngưỡng mới.
- Bậc theo thành tích (phải ngồi N vụ nhỏ nhất quán rồi mới được ngồi vụ lớn) cày được trong hệ này vì ba lý do: bỏ phiếu theo đa số ở vụ dễ gần như không tốn gì; kẻ tấn công có nhiều vé nên trúng ghế tỷ lệ với số ví; và kẻ tấn công có thể tự tạo các chiến dịch siêu nhỏ để sinh vụ cho chính đàn ví của mình. Bậc thành tích chỉ có giá trị nếu việc tạo vụ tốn kém và thành tích gắn với một danh tính khan hiếm (PoP), đúng như lập luận "phải phá cả hai" của Kleros.
- Bậc thành tích còn có mặt trái: nó thu hẹp tập Judge đủ điều kiện cho vụ lớn, làm tăng a của bất kỳ ai đã kiên nhẫn cày trước. Cùng cơ chế với việc stake mỗi ghế tăng theo giá trị vụ (mục 2).
- Uy tín không chuyển nhượng gắn với ví thì vẫn chuyển nhượng được bằng cách bán khóa riêng; chỉ uy tín gắn với PoP mới thực sự khó bán, và khi đó quay lại giới hạn của PoP (cho thuê danh tính).

### Gaps
- Không tìm thấy nghiên cứu hay sự cố được ghi nhận nào về cày uy tín hoặc cày thâm niên trong Kleros, Aragon Court hay UMA; cũng không có số đo nào về hiệu quả của tuổi stake trong tòa phi tập trung. Đây là khoảng trống thật của tài liệu, không phải bằng chứng rằng nó không xảy ra.
- Tham số cụ thể của các tòa Kleros (stake tối thiểu từng tòa, tỷ lệ phạt) chưa lấy được từ tài liệu chính thức trong phiên này.
- Một bài tiếp thị (Chainscore) nêu Kleros đã xử hơn 8.000 vụ với tỷ lệ nhất quán trên 95%; tôi không kiểm chứng được và không nên trích.
- Trạng thái Kleros 2.0: bản Beta chạy trên Arbitrum One song song với 1.0, đạt 100 vụ vào 09/2025, tháng 2/2026 còn xử lý phát hiện kiểm toán Certora; tôi không tìm thấy nguồn xác nhận đã ra mắt mainnet đầy đủ hay các dispute kit "gated" đã chạy thật — [Kleros dev update 09/2025](https://blog.kleros.io/kleros-development-update-september-2025), [02/2026](https://blog.kleros.io/kleros-development-update-february-2026), [Arbitrum forum](https://forum.arbitrum.foundation/t/introducing-kleros-2-0-beta-decentralized-justice-built-on-arbitrum-one/28136).

---

## 5. Giới hạn giá trị chịu rủi ro thay vì ngăn Sybil: trần giá trị vụ, thế chấp đủ cho hội đồng, quỹ bảo hiểm

### Takeaway
Khung chuẩn trong ngành là bất đẳng thức "chi phí làm hỏng > lợi nhuận từ làm hỏng" (UMA, Augur), và sự cố Polymarket tháng 3/2025 cho thấy bất đẳng thức này vỡ ngay khi một vụ đơn lẻ lớn so với lượng stake thực sự bỏ phiếu. Với hệ thống đang xét, tổng stake của hội đồng chỉ bằng 15% giá trị quyết định và không bị phạt khi phán sai, nên hiện tại không có giới hạn rủi ro nào theo nghĩa này; các cơ chế giới hạn đều là logic hợp đồng thuần, triển khai được trên Arc.

### Cited Findings
- UMA: mục tiêu là giữ giá mua 51% UMA cao hơn lợi nhuận từ việc làm hỏng oracle; PfC toàn hệ là tổng PfC của mọi hợp đồng tài chính đăng ký với DVM. **[snippet]** — [UMA docs: tokenomics](https://contracts.docs.umaproject.org/uma-tokenholders/uma-tokenomics)
- UMA tự nêu hạn chế: hợp đồng không đăng ký nhưng vẫn dựa vào DVM làm PfC thật cao hơn con số tính được, khi đó bảo đảm có thể không còn đúng; tấn công hối lộ là rủi ro khi kiểm soát 50% token rẻ hơn mua đứt. **[snippet]** — [UMA docs: known issues](https://contracts.docs.umaproject.org/oracle/known-issues)
- Sự cố thực tế: thị trường Polymarket khoảng 7 triệu USD về thỏa thuận khoáng sản Ukraine (24–25/03/2025) được phân xử "yes" dù chưa có thỏa thuận; một cá voi UMA dùng khoảng 5 triệu token qua ba tài khoản, chiếm khoảng 25% số phiếu; Polymarket gọi là "unprecedented" và không hoàn tiền. Con số 25% và 5 triệu UMA đến từ phân tích on-chain của một nhà nghiên cứu được báo chí dẫn lại, không phải nguồn sơ cấp. **[snippet]** — [The Block, 26/03/2025](https://www.theblock.co/post/348171); [Cointelegraph](https://cointelegraph.com/news/polymarket-trump-ukraine-bet-whale-governance-attack); [Web3 Is Going Just Great](https://web3isgoinggreat.com/single/polymarket-governance-attack)
- Augur: độ tin cậy của quá trình fork gắn với vốn hóa REP; white paper Augur Lituus (01/2026) được tường thuật là ước tính tấn công tốn khoảng 134% định giá pha loãng hoàn toàn của oracle, so với khoảng 92% ở thiết kế Augur trước. Nguồn thứ cấp. **[snippet]** — [The Defiant: Augur Lituus](https://thedefiant.io/news/defi/augur-reveals-augur-lituus-oracle-whitepaper)
- Kháng cáo leo thang như một cách giới hạn rủi ro: Accord tăng hội đồng từ 3 lên 31 qua các vòng để tăng chi phí giữ phán quyết bị chiếm; Kleros dựa vào vòng kháng cáo muộn nơi kẻ tấn công cần hơn 50% stake. **[đã mở trang]** — [arXiv:2610.20666](https://arxiv.org/abs/2610.20666); [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)

### Inferences
- Áp khung CoC > PfC vào một vụ: PfC = B (ngân sách mốc). Hiện tại CoC xấp xỉ 0 vì stake hoàn lại đủ. Nếu thêm phạt toàn bộ stake của phe đa số khi phán quyết bị lật, CoC = 2s = 10% B, vẫn nhỏ hơn B mười lần.
- Thế chấp đủ cho hội đồng nghĩa là 2s ≥ B (hai ghế đa số đủ đền) tức s ≥ 50% B, hoặc 3s ≥ B tức s ≥ 33% B: cao gấp 7 đến 10 lần mức 5% hiện nay. Nó cho phép đền bù trọn vẹn một phán quyết sai, nhưng (i) cần một cơ chế xác định "sai" mà bản thân không bị cùng đàn Sybil kiểm soát, và (ii) làm tập Judge đủ điều kiện mỏng đi mạnh.
- Phương án rẻ vốn hơn mà tài liệu ủng hộ là trò chơi leo thang: bất kỳ ai cũng có thể đặt cọc để kháng cáo, mỗi vòng hội đồng lớn hơn (3 → 7 → 15 → 31), stake của phe thua ở vòng dưới trả cho phe thắng và người kháng cáo. Theo bảng mục 2, kẻ có a = 30% thắng 21,6% ở n = 3 nhưng chỉ 0,95% ở n = 31. Chi phí là thời gian và cần đủ số Judge trung thực cho vòng lớn.
- Trần giá trị vụ theo stake trung thực: quy tắc dạng "ngân sách mốc không vượt quá một bội số của tổng stake đủ điều kiện đã có tuổi" là phiên bản từng vụ của CoC > PfC. Nó là logic hợp đồng thuần nhưng kẻ tấn công có thể tự bơm stake để nâng trần, nên chỉ có nghĩa khi đi kèm slashing.
- Quỹ bảo hiểm trích từ phí giao thức giới hạn thiệt hại cho backer mà không cần ngăn Sybil, nhưng tạo động cơ tấn công chính quỹ và cần một cơ chế xét bồi thường, tức lại là một tòa khác.
- Tất cả phương án ở mục này (slashing có điều kiện, kháng cáo leo thang, trần giá trị, quỹ bảo hiểm) không cần admin, oracle hay máy chủ, nên triển khai được trên Arc ngay năm 2026; ràng buộc thực tế là số Judge trung thực và nguồn ngẫu nhiên.

### Gaps
- Điều kiện an toàn fork của Augur v1/v2 dạng "vốn hóa REP phải lớn hơn khoảng 3 lần open interest" tôi nhớ từ white paper nhưng **không xác minh được trong phiên này**; không nên trích số nếu chưa kiểm tra.
- Chưa nghiên cứu được: cơ chế redistribution của EigenLayer (dùng stake bị phạt để đền nạn nhân), quỹ bảo hiểm kiểu Nexus Mutual/Sherlock, và trò chơi đặt cọc leo thang của UMA Optimistic Oracle. Truy vấn tìm kiếm cho nhóm này trả kết quả nhiễu.
- Không tìm thấy hệ thống tòa on-chain nào đang chạy mà hội đồng được thế chấp đủ 100% giá trị quyết định; phần tính ở trên là suy luận của tôi.
- Tài liệu UMA trích ở đây thuộc các phiên bản khác nhau (v1 và DVM 2.0); cần kiểm tra phiên bản trước khi trích tham số.

---

## 6. Phân tích học thuật và trong ngành 2019–2026 về tấn công Sybil vào tòa phi tập trung, hội đồng tài trợ, quadratic funding: số đo được

### Takeaway
Số đo đáng tin tập trung ở quadratic funding và airdrop (tỷ lệ Sybil bị gắn cờ từ khoảng 6% đến 28% tùy vòng và phương pháp) và ở một sự cố oracle có trọng số token (Polymarket/UMA, 2025); tôi không tìm thấy vụ tấn công Sybil thành công nào được ghi nhận công khai vào một tòa bốc thăm kiểu Kleros, và cũng không có số đo nào cho loại tòa đó.

### Cited Findings
- Gitcoin GR11 (BlockScience): ước lượng tỷ lệ Sybil 6,4%, khoảng tin cậy 95% từ 3,6% đến 9,3%. **[snippet]** — [BlockScience, GR11 evaluation](https://medium.com/block-science/gitcoin-grants-round-11-anti-fraud-evaluation-results-50f4b0f15125)
- Gitcoin GR12 (12/2021): 8.100 trong 28.987 tài khoản đóng góp bị gắn cờ (27,9%), tương ứng 21,7% số lượt đóng góp; ước lượng tỷ lệ Sybil 26,3% (24,2% đến 28,4%, 95% CI). Chênh lệch lớn so với GR11 cho thấy ước lượng phụ thuộc mạnh vào phương pháp và vòng. **[snippet]** — [BlockScience, GR12 evaluation](https://medium.com/block-science/gitcoin-grants-round-12-evaluation-results-bf01fe4c9641); [Sybil report GR12](https://hackmd.io/@bsci-gitcoin/HJdaK6yoY)
- Gitcoin GR14: số tài khoản bị "squelch" gấp 7,8 lần GR13 và gấp 2 lần GR12. **[snippet]** — [GR14 Governance Brief](https://gov.gitcoin.co/t/gr14-governance-brief/11050)
- LayerZero 2024: 803.093 địa chỉ Sybil tiềm năng (khoảng 13% của khoảng 6 triệu), từ danh sách ban đầu khoảng 2 triệu. Optimism 2022: hơn 17.000 ví, 6,83% số ví đủ điều kiện. Hai tỷ lệ có mẫu số khác nhau, không so trực tiếp được. **[snippet]** — [The Defiant](https://thedefiant.io/layerzero-labs-identifies-800-000-potential-sybil-addresses-in-public-list); [The Defiant: LayerZero self-report](https://thedefiant.io/news/defi/layerzero-tells-sybil-farmers-to-out-themselves-or-face-airdrop-exclusion)
- DAO voting (Circle Research, 2026): khuếch đại Sybil 1.172× đến 4.039× dưới Quadratic Voting khi phát lại đề xuất của ENS, Compound, Uniswap, Arbitrum, ZKsync; trên 229.000× với quy tắc dốc hơn. Đây là mô phỏng phản thực tế, không phải tấn công đã xảy ra. **[đã mở trang abstract]** — [arXiv:2605.18990](https://arxiv.org/abs/2605.18990)
- Oracle có trọng số token: thị trường Polymarket khoảng 7 triệu USD bị phân xử sai tháng 3/2025, một cá voi chiếm khoảng 25% số phiếu qua ba tài khoản. **[snippet]** — [The Block](https://www.theblock.co/post/348171)
- World ID: "several hundred cases" gian lận theo chính Worldcoin (2023), giá chợ đen được báo "$30 or less". **[snippet]** — [The Block, 05/2023](https://www.theblock.co/post/231433/worldcoin-iris-black-market)
- Kleros SBT: bảng ngưỡng stake cần để tấn công khi k nguồn SBT bị hỏng (0,397 / 0,317 / 0,250 / 1/(k+1)) là kết quả phân tích, không phải đo thực nghiệm. **[đã mở trang]** — [Kleros blog 2024](https://blog.kleros.io/research-topics-in-kleros-juror-selection-blockchain-identity-soulbound-tokens-and-models-of-attack-resistance)
- Tài liệu nền: tổng quan PoP chủ quan (2020), MeritRank (2022/2025), Accord (10/2026). — [arXiv:2008.05300](https://arxiv.org/abs/2008.05300); [arXiv:2207.09950](https://arxiv.org/abs/2207.09950); [arXiv:2610.20666](https://arxiv.org/abs/2610.20666)

### Inferences
- Ở những nơi danh tính miễn phí và phần thưởng tỷ lệ với số danh tính, tỷ lệ Sybil đo được nằm ở mức hai chữ số phần trăm ngay cả khi có phòng thủ chủ động. Hệ thống đang xét có rào vốn (stake mỗi vé) nên không so sánh trực tiếp được, nhưng dữ liệu này bác bỏ giả định "ít người chịu khó vận hành nhiều ví".
- Sự cố UMA cho thấy rủi ro thực tế không cần đến 51%: 25% số phiếu thực bỏ là đủ khi tỷ lệ tham gia thấp. Tương ứng trong hệ đang xét là tỷ lệ Judge trung thực thực sự claim trong cửa sổ 1 ngày (ρ ở mục 2).
- Tóm tắt khả năng triển khai trên Arc năm 2026, không cần admin hay máy chủ (tổng hợp của tôi):

| Biện pháp | Triển khai được trên Arc? | Tác dụng thật | Giá phải trả |
|---|---|---|---|
| Vé stake cố định (hiện tại) | Có | Trung tính Sybil theo vốn; không răn đe vì không có vốn chịu rủi ro | Stake trung thực vượt mức bị lãng phí |
| Bốc thăm theo trọng số stake (cây tổng kiểu Kleros) | Có, logic thuần | Tính cả stake trung thực lớn, giảm a của kẻ tấn công | Cá voi công khai; vẫn cần ngẫu nhiên tốt |
| Slashing phe thua + kháng cáo leo thang | Có, logic thuần | Tạo vốn chịu rủi ro; giảm xác suất chiếm theo n | Chậm hơn; cần đủ Judge cho vòng lớn |
| Hội đồng lớn hơn (5, 7, 9) | Có | Giảm phương sai (xem bảng mục 2) | Phí và số Judge cần có tăng |
| Tuổi stake / khóa rút | Có | Tăng chi phí tuyến tính, chặn Sybil đúng lúc | Vốn Judge kém linh hoạt |
| Trần giá trị vụ theo stake | Có | Giới hạn thiệt hại mỗi vụ | Chặn chiến dịch lớn khi hệ còn nhỏ |
| Thế chấp đủ cho hội đồng | Có | Đền được phán quyết sai | Stake cao gấp 7–10 lần |
| World ID một người một ghế | Có verifier trên Arc | Thêm giá mỗi danh tính | Phụ thuộc World (proxy nâng cấp được, Orb); mất tính không cần cấp phép thuần túy |
| PoH v2, Passport, Coinbase, EAS | Không có trên Arc | — | Cần cầu nối hoặc attester tin cậy |
| Bậc thành tích / uy tín thuần on-chain | Có | Yếu, cày được nếu không gắn PoP | Thu hẹp tập Judge vụ lớn |

### Gaps
- Không tìm thấy vụ tấn công Sybil hay 51% thành công nào được ghi nhận vào Kleros, Aragon Court hay một tòa bốc thăm tương tự; không thể kết luận là chưa từng xảy ra.
- Không tìm thấy số đo về Sybil trong hội đồng retroactive funding (ví dụ Optimism RetroPGF) hay hội đồng tài trợ DAO.
- Chưa lấy được số liệu Gitcoin sau GR15 (thời kỳ Passport, phát hiện bằng mô hình ở GG18–GG24) và chưa có precision/recall của các quy trình gắn cờ; các tỷ lệ ở trên là "bị gắn cờ", không phải "đã xác nhận là Sybil".
- Các số của BlockScience và LayerZero lấy từ đoạn trích tìm kiếm; nên mở trang gốc trước khi đưa vào báo cáo cuối.
- Tỷ lệ Sybil của airdrop Arbitrum: không tìm được con số có nguồn.
