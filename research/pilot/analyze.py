"""Phân tích kết quả thử nghiệm trong nhóm: độ chính xác của người chấm, và mức độ các lỗi
đi cùng nhau (mô hình giả định các Judge sai độc lập).

Đặt các tệp ket-qua-*.json tải từ cham.html vào research/pilot/results/ rồi chạy:

    python research/pilot/analyze.py

Đây là thử nghiệm sơ bộ: ít người chấm, người chấm biết cơ chế, bằng chứng là văn bản viết
sẵn. Con số thu được là một ước lượng thô của p, không đại diện cho Judge ngoài thực tế.
"""
import glob
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import appeal_model  # noqa: E402


def wilson(successes, n, z=1.96):
    """Khoảng tin cậy Wilson 95% cho một tỉ lệ."""
    if n == 0:
        return 0.0, 1.0
    p = successes / n
    centre = p + z * z / (2 * n)
    spread = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return max(0.0, (centre - spread) / (1 + z * z / n)), min(1.0, (centre + spread) / (1 + z * z / n))


def analyse(results, answers):
    """results: [{participant, answers: [{id, vote, seconds}]}]; answers: {id: {truth, difficulty}}."""
    rows = [
        (r["participant"], a["id"], a["vote"] == answers[a["id"]]["truth"], a.get("seconds", 0))
        for r in results
        for a in r["answers"]
        if a["id"] in answers
    ]
    out = {"judgements": len(rows), "participants": len(results)}
    right = sum(ok for _, _, ok, _ in rows)
    out["accuracy"] = (right, len(rows), *wilson(right, len(rows)))

    def subset(keep):
        picked = [ok for _, case, ok, _ in rows if keep(case)]
        return sum(picked), len(picked), *wilson(sum(picked), len(picked))

    # Hai loại sai có hậu quả khác nhau: PASS cho việc tồi làm backer mất tiền.
    out["good_work"] = subset(lambda c: answers[c]["truth"] == "PASS")
    out["bad_work"] = subset(lambda c: answers[c]["truth"] == "FAIL")
    out["by_difficulty"] = {d: subset(lambda c, d=d: answers[c]["difficulty"] == d) for d in (1, 2, 3)}
    out["by_participant"] = {
        who: (sum(ok for w, _, ok, _ in rows if w == who), sum(1 for w, _, _, _ in rows if w == who))
        for who in sorted({w for w, _, _, _ in rows})
    }
    seconds = sorted(s for _, _, _, s in rows)
    out["median_seconds"] = seconds[len(seconds) // 2] if seconds else 0

    # Lỗi có đi cùng nhau không? Với mỗi cặp người chấm, so tỉ lệ "cả hai cùng sai" quan sát
    # được với tích hai tỉ lệ sai (điều sẽ xảy ra nếu họ sai độc lập).
    wrong = {}
    for who, case, ok, _ in rows:
        wrong.setdefault(who, {})[case] = not ok
    observed = expected = pairs = 0.0
    people = sorted(wrong)
    for i, a in enumerate(people):
        for b in people[i + 1:]:
            shared = [c for c in wrong[a] if c in wrong[b]]
            if not shared:
                continue
            ea = sum(wrong[a][c] for c in shared) / len(shared)
            eb = sum(wrong[b][c] for c in shared) / len(shared)
            observed += sum(wrong[a][c] and wrong[b][c] for c in shared) / len(shared)
            expected += ea * eb
            pairs += 1
    out["both_wrong"] = (observed / pairs, expected / pairs) if pairs else None
    return out


def report(out):
    pct = lambda t: f"{t[0]}/{t[1]} = {t[0] / t[1]:.1%} (95%: {t[2]:.1%}–{t[3]:.1%})" if t[1] else "không có dữ liệu"
    print(f"{out['participants']} người chấm, {out['judgements']} lượt chấm, trung vị {out['median_seconds']} giây mỗi vụ\n")
    print("Chấm đúng, tất cả:        ", pct(out["accuracy"]))
    print("Việc đạt, chấm PASS:      ", pct(out["good_work"]))
    print("Việc không đạt, chấm FAIL:", pct(out["bad_work"]))
    for d, name in ((1, "dễ"), (2, "vừa"), (3, "khó")):
        print(f"Vụ {name:<4}                  ", pct(out["by_difficulty"][d]))
    print("\nTừng người:", ", ".join(f"{w} {r}/{n}" for w, (r, n) in out["by_participant"].items()))
    if out["both_wrong"]:
        seen, independent = out["both_wrong"]
        print(f"\nHai người cùng sai một vụ: quan sát {seen:.1%}, nếu độc lập sẽ là {independent:.1%}")
        if independent > 0 and seen > 1.5 * independent:
            print("  → Lỗi đi cùng nhau rõ rệt: các con số của mô hình (giả định độc lập) là lạc quan.")
    if out["accuracy"][1]:
        print("\nĐưa vào mô hình tòa (không ai kháng cáo, Judge vắng 10%, không có kẻ tấn công):")
        for label, p in (("cận dưới", out["accuracy"][2]), ("ước lượng", out["accuracy"][0] / out["accuracy"][1]), ("cận trên", out["accuracy"][3])):
            p = min(max(p, 0.5), 0.999)
            bad = [appeal_model.paid(False, p, 0.1, 0, rules, 0) for rules in ("v1.1", "v1.3", "v1.5")]
            good = 1 - appeal_model.paid(True, p, 0.1, 0, "v1.5", 0)
            print(f"  p = {p:.1%} ({label}): việc tồi được trả v1.1 {bad[0]:.1%}, v1.3 {bad[1]:.1%}, v1.5 {bad[2]:.1%}; việc tốt bị từ chối (v1.5) {good:.1%}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")  # the Windows console defaults to a legacy codepage
    answers = json.load(open(os.path.join(HERE, "answers.json"), encoding="utf-8"))["answers"]
    files = sorted(glob.glob(os.path.join(HERE, "results", "*.json")))
    if not files:
        sys.exit("Chưa có tệp kết quả nào trong research/pilot/results/.")
    report(analyse([json.load(open(f, encoding="utf-8")) for f in files], answers))
