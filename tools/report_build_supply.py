"""Summarize only the adopted, paired acquisition runs (not preparation output)."""
import collections
import hashlib
import json
from pathlib import Path
import shutil

REPO = Path(__file__).resolve().parents[1]
ROOT = REPO / "qa_runtime/build_supply_20261125"
REPORT = REPO / "docs/qa/reports/build_supply_2026-11-25"
PROJECT = next(p.parent for p in REPO.glob("*/project.godot"))
LABELS = ["adopted_natural_old", "adopted_natural_new", "adopted_fork_old",
          "adopted_fork_new", "control_first_old", "control_first_new"]


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def families(deck):
    return dict(collections.Counter(x.split("_")[0] for x in deck))


def main():
    REPORT.mkdir(parents=True, exist_ok=True)
    runs = []
    detailed = []
    checks = battles = 0
    for label in LABELS:
        manifest = read(ROOT / label / "runner.json")
        assert not manifest["source_changes"]
        assert all(j["ok"] for j in manifest["runs"])
        for path in sorted((ROOT / label).rglob("result.json")):
            r = read(path)
            assert not r["failures"]
            checks += r["checks"]
            battles += len(r["battles"])
            quotes = [d for d in r["decisions"] if d["kind"] == "supply_quote"]
            purchases = [t for t in r["transactions"] if t["action"] == "purchase"]
            end = r["end"]
            counts = families(end["deck"])
            before_final = r["milestones"].get("before_final", {})
            row = dict(label=label, seed=r["seed"], battles=len(r["battles"]), completed=r["completed"],
                       end_region=end["display_region"], fire=counts.get("bore", 0),
                       control=counts.get("push", 0) + counts.get("disrupt", 0), arc=counts.get("arc", 0),
                       end_credits=end["credits"], before_final_credits=before_final.get("credits"),
                       parts=end["parts"], deck=end["deck"], quotes=len(quotes),
                       fire_quotes=sum(any(o["type"] == "ammo" and (o["id"].startswith("bore") or "bore" in o.get("rounds", [])) for o in q["offers"]) for q in quotes),
                       contextual_quotes=sum(any("build_supply_version" in o for o in q["offers"]) for q in quotes),
                       contextual_purchases=sum("build_supply_version" in p["detail"].get("offer", {}) for p in purchases),
                       checks=r["checks"], result=str(path.relative_to(REPO)).replace("\\", "/"))
            runs.append(row)
            detailed.append(dict(label=label, seed=r["seed"], source=r.get("source"),
                                 quotes=quotes, purchases=purchases, milestones=r["milestones"],
                                 reward_choices=[d for d in r["decisions"] if d["kind"] in ["reward", "gate"]]))
    follow = read(ROOT / "followup/result.json")
    assert not follow["failures"]
    rules = read(ROOT / "rules_release/rules.json")
    assert not rules["failures"]
    matched = []
    for old_label, new_label in [("adopted_natural_old", "adopted_natural_new"), ("control_first_old", "control_first_new")]:
        for seed in [17, 43]:
            pair = [read(next((ROOT / label / f"control_{seed}").rglob("result.json"))) for label in [old_label, new_label]]
            prefix = [[d for d in r["decisions"] if d["kind"] != "supply_quote" and d["region"] < 3] for r in pair]
            assert prefix[0] == prefix[1]
            matched.append(dict(old=old_label, new=new_label, seed=seed, prefix_decisions=len(prefix[0])))
    for seed in [17, 43]:
        pair = [read(next((ROOT / label / f"control_{seed}").rglob("result.json"))) for label in ["adopted_fork_old", "adopted_fork_new"]]
        assert pair[0]["source"] == pair[1]["source"] and pair[0]["start"] == pair[1]["start"]
        a, b = pair[0]["draw_stream"], pair[1]["draw_stream"]
        assert a[:min(len(a), len(b))] == b[:min(len(a), len(b))]
    snapshot = read(ROOT / "before/sources.json")
    changed = [s["path"] for s in snapshot if hashlib.sha256((PROJECT / s["path"]).read_bytes()).hexdigest() != s["sha256"]]
    known = {s["path"] for s in snapshot}
    added = sorted(str(p.relative_to(PROJECT)).replace("\\", "/") for p in (PROJECT / "redesign").rglob("*") if p.suffix in [".gd", ".tscn", ".tres"] and str(p.relative_to(PROJECT)).replace("\\", "/") not in known)
    final_replays = [dict(source=r["source_label"], seed=r["seed"], policy=r["requested_policy"],
                          shots=r["shots"], actions=r["turns"], counts=r["counts"],
                          replay=r["campaign_replay"]) for r in follow["results"]]
    summary = dict(runs=runs, journey_battles=battles, journey_checks=checks,
                   followup_checks=follow["checks"], followup_comparisons=len(final_replays),
                   rules_checks=rules["checks"], runtime_snapshot=len(snapshot), changed=changed, added=added,
                   final_replays=final_replays, matched_prefixes=matched, same_earned_forks=[17,43],
                   scope="actual acquisition branches and fixed public policies, not human win rates")
    (REPORT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    (REPORT / "acquisition.json").write_text(json.dumps(detailed, ensure_ascii=False, indent=2), encoding="utf-8")
    table = ["# 실제 공급·획득 대조", "", "총액은 승패/정산 시점에 따라 다르므로 최종전 입장 직전 잔액을 따로 표시한다.", "",
             "| 경로 | 시드 | 소이탄 | 차단·충격 | 전격탄 | 소이 진열 | 관련 진열/구매 | 도달/정책 완주 | 최종전 직전Cr |", "| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: |"]
    for r in runs:
        table.append(f"| {r['label']} | {r['seed']} | {r['fire']} | {r['control']} | {r['arc']} | {r['fire_quotes']} | {r['contextual_quotes']}/{r['contextual_purchases']} | {r['end_region']}구역 / {'완주' if r['completed'] else '패배'} | {r['before_final_credits'] if r['before_final_credits'] is not None else '—'} |")
    table += ["", "## 같은 최종 저장의 합법 입력 재생", "", "| 경로 | 시드 | 정책 | 발수/적 행동 | 실제 원정 결과 |", "| --- | ---: | --- | --- | --- |"]
    for r in final_replays:
        table.append(f"| {r['source']} | {r['seed']} | {r['policy']} | {r['shots']}/{r['actions']} | {'완료 저장/복원' if r['replay']['completed'] else '패배'} |")
    (REPORT / "tables.md").write_text("\n".join(table)+"\n", encoding="utf-8")
    for source in (ROOT / "ui_verified").glob("*.png"):
        shutil.copyfile(source, REPORT / source.name)
    print(json.dumps({k: summary[k] for k in ["journey_battles", "journey_checks", "followup_checks", "rules_checks", "changed", "added"]}))


if __name__ == "__main__":
    main()
