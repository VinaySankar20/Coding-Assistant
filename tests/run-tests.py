"""
Run the assistant's test cases against one or more local Ollama models and write a report.

Uses the SAME system message, rules, knowledge file and slash-command prompts as Continue
(read from config.yaml), so results match what you see in VS Code closely.

Usage (from the Coding-Assistant folder):
    pip install pyyaml
    python tests/run-tests.py --repo "C:/Users/<you>/MyProjects/RL78"
    python tests/run-tests.py --models qwen2.5-coder:7b-instruct-q3_K_M,qwen3.5:4b --repo ...

Everything runs locally against http://127.0.0.1:11434 - nothing leaves the laptop.
"""
import argparse, json, os, re, sys, time, urllib.request, urllib.error, datetime

try:
    import yaml
except ImportError:
    sys.exit("Missing PyYAML. Run:  pip install pyyaml")

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OLLAMA = "http://127.0.0.1:11434"


def load_config(path):
    with open(path, encoding="utf-8") as f:
        return yaml.safe_load(f)


def load_knowledge(path):
    if not os.path.exists(path):
        return ""
    text = open(path, encoding="utf-8").read()
    if text.startswith("---"):
        text = text.split("---", 2)[2]
    return text.strip()


def build_system(cfg, knowledge):
    base = cfg["models"][0].get("chatOptions", {}).get("baseSystemMessage", "")
    rules = "\n\n".join(r["rule"].strip() for r in cfg.get("rules", []))
    parts = [base.strip(), rules]
    if knowledge:
        parts.append(knowledge)
    return "\n\n".join(p for p in parts if p)


def build_user(case, cfg, repo):
    prompts = {p["name"]: p["prompt"] for p in cfg.get("prompts", [])}
    chunks = []
    if case.get("repo_file"):
        if not repo:
            return None, "needs --repo"
        fp = os.path.join(repo, case["repo_file"])
        if not os.path.exists(fp):
            return None, f"file not found: {fp}"
        lines = open(fp, encoding="utf-8", errors="replace").read().splitlines()
        a, b = case.get("lines", [1, len(lines)])
        snippet = "\n".join(lines[a - 1:b])
        chunks.append(f"```cpp {case['repo_file']} ({a}-{b})\n{snippet}\n```")
    if case.get("code"):
        chunks.append(f"```c {case.get('code_name', 'code.c')}\n{case['code']}```")
    if case.get("log"):
        chunks.append(f"Log:\n```\n{case['log']}```")
    msg = ""
    if case.get("command"):
        msg += prompts.get(case["command"], "") + "\n\n"
    msg += "\n\n".join(chunks) + ("\n\n" if chunks else "") + case["question"]
    return msg, None


def chat(model, system, user, ctx, max_tokens=2048):
    body = json.dumps({
        "model": model, "stream": False,
        "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
        "options": {"num_ctx": ctx, "temperature": 0.2, "num_predict": max_tokens},  # same cap as Continue (maxTokens)
    }).encode()
    t0 = time.time()
    # Turn off hidden "thinking" for models that support it (e.g. qwen3.x); retry without if unsupported.
    payload = json.loads(body); payload["think"] = False
    try:
        req = urllib.request.Request(OLLAMA + "/api/chat", data=json.dumps(payload).encode(), headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=900) as r:
            data = json.loads(r.read())
    except urllib.error.HTTPError:
        req = urllib.request.Request(OLLAMA + "/api/chat", data=body, headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=900) as r:
            data = json.loads(r.read())
    data["_wall"] = time.time() - t0
    return data


def check(answer, case):
    fails = []
    for rx in case.get("must", []):
        if not re.search(rx, answer):
            fails.append(f"missing: `{rx}`")
    for rx in case.get("must_not", []):
        if re.search(rx, answer):
            fails.append(f"should not contain: `{rx}`")
    return fails


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default=os.path.join(ROOT, "continue", "config.yaml"))
    ap.add_argument("--knowledge", default=os.path.join(ROOT, "continue", "rules", "firmware-knowledge.md"))
    ap.add_argument("--cases", default=os.path.join(HERE, "test-cases.json"))
    ap.add_argument("--models", help="comma-separated Ollama model tags (default: first model in config)")
    ap.add_argument("--repo", help="path to the RL78 test repo (for repo_file cases)")
    ap.add_argument("--only", help="comma-separated case ids to run")
    ap.add_argument("--ctx", type=int, default=16384)
    ap.add_argument("--max-tokens", type=int, default=2048, help="answer length cap, same as maxTokens in config.yaml")
    args = ap.parse_args()

    cfg = load_config(args.config)
    system = build_system(cfg, load_knowledge(args.knowledge))
    models = args.models.split(",") if args.models else [cfg["models"][0]["model"]]
    cases = json.load(open(args.cases, encoding="utf-8"))["cases"]
    if args.only:
        keep = set(args.only.split(","))
        cases = [c for c in cases if c["id"] in keep]

    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    outdir = os.path.join(HERE, "results")
    os.makedirs(outdir, exist_ok=True)
    report = os.path.join(outdir, f"report-{stamp}.md")
    summary, details = [], []

    for model in models:
        passed = total = 0
        for case in cases:
            user, err = build_user(case, cfg, args.repo)
            if err:
                print(f"[SKIP] {model} {case['id']}: {err}")
                summary.append(f"| {model} | {case['id']} | SKIP | {err} | | |")
                continue
            total += 1
            print(f"[RUN ] {model} {case['id']} ...", flush=True)
            try:
                d = chat(model, system, user, args.ctx, args.max_tokens)
            except Exception as e:
                print(f"[ERR ] {e}")
                summary.append(f"| {model} | {case['id']} | ERROR | {e} | | |")
                continue
            ans = d.get("message", {}).get("content", "")
            fails = check(ans, case)
            ok = not fails
            passed += ok
            ev = d.get("eval_count", 0); ed = d.get("eval_duration", 1) / 1e9
            pe = d.get("prompt_eval_count", 0); pd = max(d.get("prompt_eval_duration", 1) / 1e9, 1e-9)
            speed = f"{ev/ed:.0f} out / {pe/pd:.0f} in tok/s"
            print(f"[{'PASS' if ok else 'FAIL'}] {case['id']}  {d['_wall']:.0f}s  {speed}")
            for f in fails:
                print(f"         {f}")
            summary.append(f"| {model} | {case['id']} | {'PASS' if ok else 'FAIL'} | {'; '.join(fails) or '-'} | {d['_wall']:.0f}s | {speed} |")
            details.append(f"### {model} - {case['id']} ({'PASS' if ok else 'FAIL'})\nGoal: {case.get('goal','')}\n\n"
                           f"**Question:** {case['question']}\n\n**Answer:**\n\n{ans}\n\n---\n")
        print(f"== {model}: {passed}/{total} passed ==")
        summary.append(f"| **{model}** | **total** | **{passed}/{total}** | | | |")

    with open(report, "w", encoding="utf-8") as f:
        f.write(f"# Assistant test report {stamp}\n\nContext: {args.ctx} tokens\n\n")
        f.write("| Model | Case | Result | Problems | Time | Speed |\n|---|---|---|---|---|---|\n")
        f.write("\n".join(summary) + "\n\n## Answers\n\n" + "\n".join(details))
    print(f"\nReport: {report}")


if __name__ == "__main__":
    main()
