# Local Firmware Coding Assistant

A private AI coding assistant for embedded firmware (Renesas AVR project, C/C++).
It runs **100% on the laptop** - no code, logs or notes are sent to the internet.

## What it does
- Analyses bugs from a **description + the files/functions you suspect** (log optional).
- Checks **communication logs between modules** (UART, SPI, I2C, message queues...) against the code.
- **Suggests** small changes at exact lines - you review and accept/reject every change.
- Changes **existing files only**, never creates new files, never touches commented-out code.
- Gives **hardware test steps** (JTAG/SWD breakpoints, watch variables), because it cannot build or flash.
- Has a **reviewed memory**: a notes file about the codebase that you approve line by line.
- Extras: **cppcheck** quick check, **UART log capture** tool, **test set** to compare rules and models.

It does NOT compile, flash or test. You still build in CubeSuite+/CodeWarrior and flash over JTAG/SWD.

## How it is built

```
VS Code + Continue extension   ->  chat, Edit mode, slash commands, diff review
        |
Ollama (127.0.0.1 only)        ->  runs the models locally
        |
Qwen3.5 4B (3.3 GB)            ->  DEFAULT for Chat + Plan (analysis, reviews, search)
Qwen2.5-Coder 7B (Q3, 3.8 GB)  ->  Edit mode (Ctrl+I) + Apply; 100% on the 6 GB GPU
```

| Part | Why |
|---|---|
| **Ollama** | Free, open-source local model server. Only listens on this laptop. |
| **Qwen3.5 4B (default chat)** | Newer model, more accurate in tests: found the missing `volatile`, found 2 removed semicolons with exact lines (the 7B missed them). Also does Plan-mode search. Thinking mode off. |
| **Qwen2.5-Coder 7B Q3 (edits)** | Concise, predictable code edits for Edit mode and Apply. The Q3 build fits 100% on a 6 GB GPU with 16k context; the default Q4 build spilled onto the CPU. |
| **Continue (VS Code)** | Edit mode changes only selected lines; Chat answers with small Apply-able blocks. Rules + slash commands. |
| **Custom chat system message** | Replaces Continue's default (which made the model rewrite whole files). |
| **Flash attention + q8 KV cache** | Halve the memory long context needs, so 16k context fits on the GPU. |
| **Autocomplete off** | A second model running all the time would not fit in 6 GB. |

## Files in this folder

| File | What it is | Goes to |
|---|---|---|
| `setup.bat` + `setup.ps1` | **One-click setup**: installs, configures, tests GPU fit + speed | run from this folder |
| `update.bat` | Copies the latest config/rules/settings only (no installs) | run from this folder |
| `continue/config.yaml` | 2 models (Qwen3.5 4B chat, Qwen2.5-Coder edits), chat system message, 9 rules, 8 slash commands | `%USERPROFILE%\.continue\` |
| `continue/rules/firmware-knowledge.md` | The assistant's memory (template to fill) | `%USERPROFILE%\.continue\rules\` |
| `continue/.continueignore` | Build output/binaries Continue must never read | `%USERPROFILE%\.continue\` |
| `vscode/tasks.json` | "Firmware: cppcheck current file" task | `%APPDATA%\Code\User\` |
| `tools/capture-log.bat` | Saves a UART log with timestamps to `%USERPROFILE%\fw-logs` | run when needed |
| `tests/` | Test questions + `run-tests.py` (pass/fail report per model) | for tuning |
| `SETUP.md` | Full install + daily-use guide | keep anywhere |
| `PHASE2-AGENT-PLAN.md` | Design for the own agent (future) | keep anywhere |

Nothing is added to the firmware repository.

## Rules the assistant always follows
1. Firmware helper only - cannot build/run; every fix ends with how to verify on hardware.
2. Modify existing files only - no new files, minimal changes in the existing style.
3. Analyse the user's suspect files/functions/log first; say when it looks wider.
4. Cite file + function and exact log lines; mark guesses as `ASSUMPTION:`.
5. Embedded C/C++ discipline - ISR safety, volatile/atomic, no heap in time-critical code, timeouts, bounds, byte order.
6. Never remove or change commented-out code unless asked.
7. Never change a file it has not seen; never invent names; refuse to write code if no code is attached.
8. Reuse existing drivers/helpers and call sites (never start/init something twice); a feature includes init + use.
9. Answers as numbered small changes: `Change N - file, line ~N, in function` + a block with exact unchanged lines around the change.

Rules 6-9 and the custom system message were added after testing (see below).

## Slash commands
| Command | Use |
|---|---|
| `/analyze-bug` | Bug description + suspect code -> ranked causes, fix, JTAG checks |
| `/analyze-comm` | Module communication log + code -> timeline, missing replies, wrong fields, fix |
| `/implement-spec` | Feature description -> plan + changes in existing files |
| `/review-change` | Review code for firmware risks before building |
| `/hw-test-plan` | Test steps on the AVR for a change |
| `/add-log` | Debug print at a spot, using the project's own print function |
| `/init-knowledge` | Draft project overview notes from key files |
| `/remember` | Draft notes from the session - you check them before saving |

## Daily workflow
- **Small exact change:** select lines -> **Ctrl+I** (Edit mode) -> instruction -> Accept -> Ctrl+S.
- **Question / analysis:** select code -> **Ctrl+L** -> slash command or question in **Chat**.
- **Don't know where to look:** switch the mode to **Plan** (default model Qwen3.5 4B searches the repo).
- **Syntax errors:** trust VS Code's red underlines / error count and cppcheck, not the AI.
- **Before building:** Terminal -> Run Task -> *Firmware: cppcheck current file*.
- **Comms problem:** `tools\capture-log.bat` -> select failure window -> Ctrl+L -> `/analyze-comm`.

## How the memory works
The model never learns by itself. Fill `firmware-knowledge.md` once with `/init-knowledge`, then after
sessions run `/remember`, check each note, and paste the correct ones in. The file is sent with every
request - keep it under ~150 lines.

## Privacy
- Ollama only on `127.0.0.1`, no Ollama account, no `-cloud` models.
- Continue: not signed in, telemetry off. VS Code telemetry off.
- Other AI extensions (Copilot, Claude Code...) must be disabled for the firmware workspace.
- Optional: firewall-block `ollama.exe` outbound after downloading the models.

## Setup
**Double-click `setup.bat`** - it does everything and prints a summary (GPU fit + speed).
After changing config or rules: **`update.bat`**, then Continue -> Main Config -> Reload.
Manual steps and troubleshooting: see SETUP.md.

## Test results (Lenovo LOQ, 2 Dec 2026)

**Speed / GPU fit**

| Model | GPU fit | Input speed | Output speed |
|---|---|---|---|
| qwen2.5-coder:7b (Q4, 4.7 GB), 4k ctx | 16% CPU / 84% GPU | ~156 tok/s (with apps closed) | ~24 tok/s |
| qwen2.5-coder:7b-instruct-q3_K_M (3.8 GB), 16k ctx | **100% GPU** | 130-180 tok/s | ~37 tok/s |

With many apps open (browsers, Steam, Epic) GPU memory was full (5.8 of 6 GB) and input reading dropped to ~1 tok/s.

**Automatic test set (tests/run-tests.py, 5 cases, answers also checked by hand)**

| Test | Qwen2.5-Coder 7B Q3 | Qwen3.5 4B |
|---|---|---|
| T1 small change at right place | Pass | Pass |
| T2 refuse without code | Pass | Pass |
| T3 no invented SPI driver | Pass ("I need to see...") | Pass (good explanation) |
| T4 ISR review (volatile, bounds) | Partial: found `rx_done` volatile, wrongly said others were volatile | Found all, but output ran away (42k chars) - runner now caps length like Continue |
| T5 checksum bug from log | Fail: skipped STX, said checksums match | Fail: included STX but added wrong (0x02+0x10+0x01+0x05 = 0x18, said 0x16) |
| Speed (output) | ~36 tok/s | ~44 tok/s |

Extra check (2 semicolons removed on purpose): Qwen3.5 4B found both with exact line numbers; Qwen2.5-Coder 7B said "no syntax errors" twice.

Takeaways: both models now follow the rules (no invented names, small changes, refuse without code).
**Exact arithmetic (checksums, CRCs, lengths) is unreliable on small models** - verify any computed value
yourself; Phase 2 moves this into ordinary code. Decision: **Qwen3.5 4B is the default for Chat/Plan**, Qwen2.5-Coder 7B Q3 for Edit mode and Apply.

**Answer quality (open-source RL78 I2C sample)**

| Test | Result | Fix applied |
|---|---|---|
| "Add SPI" | Invented `device::SPI0` in a header it never saw; only `#define`s | Rules 7-8 |
| Add a log | Rewrote the whole file (Continue default instruction) | Custom system message, rule 9 |
| Add a log, no code attached | Invented `i2c_.start()`, started I2C twice, wrong path -> "Create file" | Rules 7-8, refuse without code |
| Add a log, code attached (Ctrl+L) | **Correct**: `else` on the existing `i2c_.start(...)` call, right file, Apply button. Line number off (~115 vs 109-113); dropped a commented line | Rule 6, Edit mode recommended |

## Status: Phase 1 complete (2 Dec 2026)
| Machine | Status |
|---|---|
| Lenovo LOQ (RTX 3050 6 GB, 24 GB RAM) - test setup | Working: both models, Continue + config (10 rules incl. knowledge), 8 commands, telemetry off, cppcheck task. Tested end to end on the open-source RL78 repo. `setup.bat` itself not yet run once - do that before handing over. |
| HP Victus 15 (RTX 3050 6 GB, 12 GB RAM) - friend's laptop | Ready to install: copy the folder, double-click `setup.bat`, then `/init-knowledge` on 2-3 key firmware files. |

## Limits
- A 7B model is a helper, not a senior engineer - verify every suggestion on hardware.
- It only sees ~16k tokens per question - attach the right code (Ctrl+L), trim logs.
- Line numbers in Chat answers are approximate - the copied unchanged lines are the real anchor. Edit mode avoids this.
- The model can still be wrong on basics (it mixed up `static` globals and `static` locals) - always check answers.
- 12 GB RAM on the HP laptop: close the browser during long analyses.

## Future (Phase 2)
Own agent in Python (LangGraph + Ollama): log parser, function lookup, fixed analysis steps,
automatic fact-checking of cited code. See `PHASE2-AGENT-PLAN.md`.
