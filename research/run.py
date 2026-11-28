"""Regenerates research/results/: CSV files and the tables in TABLES.md.
    cd research && python run.py
"""
import csv
import pathlib

import model
import sim

OUT = pathlib.Path(__file__).resolve().parent / "results"
SEED = 20261128
TRIALS = 40_000
APPEAL_IF_WRONG = 0.8
APPEAL_IF_RIGHT = 0.1

pct = lambda value: f"{100 * abs(value) if abs(value) < 5e-4 else 100 * value:.1f}%"


def table(headers, rows):
    lines = ["| " + " | ".join(headers) + " |", "|" + "|".join(" --- " for _ in headers) + "|"]
    lines += ["| " + " | ".join(str(cell) for cell in row) + " |" for row in rows]
    return "\n".join(lines)


def write_csv(name, headers, rows):
    with open(OUT / name, "w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(headers)
        writer.writerows(rows)


def courts_independent():
    headers = ["p", "q", "B0 đúng", "B0 thất bại", "B1 đúng", "B1 sai", "B1 thất bại",
               "A1 đúng", "A1 sai", "Số tòa B1", "Số tòa A1"]
    rows, raw = [], []
    for p in (0.6, 0.7, 0.8, 0.9):
        for q in (0.0, 0.1, 0.2):
            b0, b1 = model.b0(p, q), model.b1(p, q)
            a1 = model.a1(p, q, APPEAL_IF_WRONG, APPEAL_IF_RIGHT)
            n1 = model.expected_courts_b1(p, q)
            n2 = model.expected_courts_a1(p, q, APPEAL_IF_WRONG, APPEAL_IF_RIGHT)
            rows.append([p, q, pct(b0[0]), pct(b0[2]), pct(b1[0]), pct(b1[1]), pct(b1[2]),
                         pct(a1[0]), pct(a1[1]), f"{n1:.2f}", f"{n2:.2f}"])
            raw.append([p, q, *b0, *b1, *a1, n1, n2])
    write_csv("courts_independent.csv",
              ["p", "q", "b0_correct", "b0_wrong", "b0_failed", "b1_correct", "b1_wrong", "b1_failed",
               "a1_correct", "a1_wrong", "a1_failed", "b1_courts", "a1_courts"], raw)
    return table(headers, rows)


def courts_correlated():
    headers = ["p", "ρ", "B1 đúng (95% CI)", "A1 đúng (95% CI)", "A1 − B1", "Số tòa B1", "Số tòa A1"]
    rows, raw = [], []
    q = 0.1
    for p in (0.7, 0.8):
        for rho in (0.0, 0.3, 0.6, 1.0):
            b1 = sim.run_courts("B1", TRIALS, SEED, p, q, rho)
            a1 = sim.run_courts("A1", TRIALS, SEED, p, q, rho, APPEAL_IF_WRONG, APPEAL_IF_RIGHT)
            ci = lambda t: "{} ({}–{})".format(pct(t.rate("correct")), *map(pct, sim.wilson(t.correct, t.trials)))
            gain = a1.rate("correct") - b1.rate("correct")
            rows.append([p, rho, ci(b1), ci(a1), f"{100 * gain:+.1f} điểm",
                         f"{b1.courts / TRIALS:.2f}", f"{a1.courts / TRIALS:.2f}"])
            raw.append([p, q, rho, TRIALS, b1.correct, b1.wrong, b1.failed, b1.courts,
                        a1.correct, a1.wrong, a1.failed, a1.courts, a1.extra["appeals"]])
    write_csv("courts_correlated.csv",
              ["p", "q", "rho", "trials", "b1_correct", "b1_wrong", "b1_failed", "b1_courts",
               "a1_correct", "a1_wrong", "a1_failed", "a1_courts", "a1_appeals"], raw)
    return table(headers, rows)


def appeal_sensitivity():
    headers = ["Kháng cáo khi phán sai", "Kháng cáo khi phán đúng", "A1 đúng", "A1 − B1", "Số tòa A1"]
    p, q = 0.7, 0.1
    base = model.b1(p, q)[0]
    rows = []
    for wrong in (0.5, 0.8, 1.0):
        for right in (0.0, 0.1, 0.3, 1.0):
            correct = model.a1(p, q, wrong, right)[0]
            rows.append([pct(wrong), pct(right), pct(correct), f"{100 * (correct - base):+.1f} điểm",
                         f"{model.expected_courts_a1(p, q, wrong, right):.2f}"])
    return table(headers, rows)


def veto_table():
    headers = ["Ngưỡng", "Tham gia", "Backer đúng", "Chiến lược", "Ví của creator",
               "Đúng khi việc tốt", "Đúng khi việc tồi", "Trung bình"]
    rows, raw = [], []
    for threshold in (0.3, 0.5):
        for turnout in (0.3, 0.6, 0.9):
            for accuracy in (0.7, 0.8):
                for strategic, hostile in ((0.0, 0.0), (0.2, 0.0), (0.0, 0.4)):
                    args = dict(backers=20, threshold=threshold, turnout=turnout,
                                backer_accuracy=accuracy, strategic=strategic, hostile_share=hostile)
                    good = model.veto(True, **args)
                    bad = model.veto(False, **args)
                    rows.append([pct(threshold), pct(turnout), pct(accuracy), pct(strategic), pct(hostile),
                                 pct(good), pct(bad), pct((good + bad) / 2)])
                    raw.append([20, threshold, turnout, accuracy, strategic, hostile, good, bad])
    write_csv("veto.csv", ["backers", "threshold", "turnout", "backer_accuracy", "strategic",
                           "hostile_share", "correct_if_good", "correct_if_bad"], raw)
    return table(headers, rows)


def capture_table():
    headers = ["Pool", "Ví do một bên kiểm soát", "Tỉ lệ", "Xác suất chiếm tòa"]
    rows = []
    for pool, counts in ((5, (1, 2, 3)), (9, (2, 3, 4)), (15, (3, 5, 7)), (30, (6, 10, 15))):
        for controlled in counts:
            rows.append([pool, controlled, pct(controlled / pool), pct(model.capture(controlled, pool))])
    return table(headers, rows)


def main():
    OUT.mkdir(exist_ok=True)
    sections = [
        ("1. Tòa với Judge độc lập (công thức đóng)", courts_independent()),
        (f"2. Sai số tương quan giữa các Judge (mô phỏng, q = 0,1, {TRIALS // 1000}.000 lượt mỗi ô)",
         courts_correlated()),
        ("3. Độ nhạy theo hành vi kháng cáo (p = 0,7, q = 0,1)", appeal_sensitivity()),
        ("4. Giải ngân lạc quan có phủ quyết (công thức đóng, 20 backer góp đều)", veto_table()),
        ("5. Chiếm tòa bằng nhiều ví (công thức đóng)", capture_table()),
    ]
    text = "# Bảng kết quả\n\nTệp này do `run.py` sinh ra; đừng sửa tay. Cách đọc và kết luận nằm ở `FINDINGS.md`.\n"
    text += f"\nA1 dùng: kháng cáo {pct(APPEAL_IF_WRONG)} khi phán sai, {pct(APPEAL_IF_RIGHT)} khi phán đúng, trừ bảng 3. Hạt giống {SEED}.\n"
    for title, body in sections:
        text += f"\n## {title}\n\n{body}\n"
    (OUT / "TABLES.md").write_text(text, encoding="utf-8", newline="\n")
    print(text)


if __name__ == "__main__":
    main()
