# Phase 2 - Own Firmware Agent (design plan)

Status: **plan only - not built yet.** Phase 1 (Continue + Ollama) is the working tool today.

## Why build it
Continue relies on a small model to plan, search and format by itself - exactly where a 7B model is weakest.
The own agent lets **ordinary code do the deterministic work** (searching, parsing, checking) and uses the
model only for the reasoning steps. Same model, better input, checked output.

| Problem seen in Phase 1 | Agent solution |
|---|---|
| Model invents function/driver names | Symbol index (ctags) - every cited name is checked to exist |
| Wrong line numbers | Code is sent with real line numbers; patches are computed by `difflib`, not by the model |
| Wrong file / "Create file" | Patch writer refuses any path that does not exist (rule enforced in code) |
| Plan mode search unreliable | Search done by ripgrep + ctags, not by model tool calls |
| Long logs do not fit in 16k | Log parser compresses logs into a timeline; chunk + summarise if needed |
| Format rules ignored | Model fills a fixed JSON schema per step; code renders the answer |

## Architecture

```
User (CLI or small web UI)
   |
LangGraph state machine
   |-- 1. Intake        : parse request (bug / comm log / feature), suspect files/functions
   |-- 2. Locate        : ripgrep + ctags -> candidate functions (no model)
   |-- 3. Read          : load only those functions with real line numbers
   |-- 4. Parse log     : (comm cases) decode frames -> timeline table (no model)
   |-- 5. Analyse       : model -> JSON {causes[], evidence[file,line], confidence}
   |-- 6. Fact-check    : verify every cited file/line/symbol exists; drop or flag the rest (no model)
   |-- 7. Propose fix   : model -> JSON {file, start_line, end_line, new_code}
   |-- 8. Validate      : path exists, no new files, commented code untouched, cppcheck on patched copy
   |-- 9. Output        : .patch file + report (causes, evidence, JTAG checks) for the user to review
   |-- 10. Memory       : user-approved notes stored per module, retrieved only when that module appears
```

## Tools (plain Python, no model)
- `ripgrep` - text search; `universal-ctags` - symbol index (definitions, callers)
- Log parser - regex profiles per log style (text tags, raw hex frames), timeline builder
- Patch builder - `difflib.unified_diff` on real file contents -> `.patch`
- Validators - path exists, no new files, comment lines unchanged, `cppcheck` on patched temp copy
- Memory store - markdown/JSON per module (same reviewed-notes idea as Phase 1)

## Reuse from Phase 1
- Rules and slash-command prompts from `config.yaml` (step prompts)
- `firmware-knowledge.md` (memory seed)
- `tests/test-cases.json` + `run-tests.py` (same tests decide if the agent beats Continue)
- Ollama + Qwen2.5-Coder Q3 (same model, same GPU fit)

## Milestones (part-time estimate)
1. **Week 1** - CLI skeleton, ctags/ripgrep locate + read with line numbers, `/analyze-bug` end to end.
2. **Week 2** - Fact-check + patch builder + validators; output `.patch` files.
3. **Week 3** - Log parser + `/analyze-comm` flow; per-module memory.
4. **Week 4** - Run the test set against Continue vs agent; simple web UI or VS Code task to call it.

## Success criteria
- Passes all Phase 1 test cases, and more than Continue on T1/T3 (exact location, no invented names).
- Zero patches to non-existent files; zero removed comment lines.
- Answer time under ~1 minute for a bug with 3 suspect files on the 6 GB GPU.
