"""Build questions.json (seed data) from the session banks and print a quality report."""
import json, importlib, sys, collections
sys.path.insert(0, 'questions')
out, report, seen = [], [], collections.Counter()
for n in range(1, 8):
    m = importlib.import_module(f's{n}')
    for i, (topic, diff, src, en, gu, hi) in enumerate(m.Q, 1):
        qid = f"S{n}-Q{i:03d}"
        langs = {}
        for code, (q, opts, expl) in (("en", en), ("gu", gu), ("hi", hi)):
            assert len(opts) == 4 and len(set(opts)) == 4, (qid, code, "options")
            langs[code] = {"question": q, "options": opts, "explanation": expl}
        seen[en[0].strip().lower()] += 1
        out.append({"id": qid, "session": n, "topic": topic, "difficulty": diff,
                    "source": src, "correct_index": 0, "i18n": langs})
dups = [q for q, c in seen.items() if c > 1]
json.dump(out, open('questions.json', 'w'), ensure_ascii=False, indent=1)
by = collections.Counter(q["session"] for q in out)
dif = collections.Counter((q["session"], q["difficulty"]) for q in out)
print("total", len(out), dict(by)); print("duplicates", dups)
for s in range(1, 8):
    print(s, {d: dif[(s, d)] for d in ("easy", "medium", "hard")})
