# Local Firmware Coding Assistant - Setup & Usage

Fully offline AI assistant for the Renesas AVR firmware (C/C++).
Stack: **VS Code + Continue extension + Ollama + Qwen2.5-Coder 7B**, all running on this laptop.
No source code, logs or notes leave the machine.

Target laptop: HP Victus 15 - Ryzen 7 7445HS - RTX 3050 6 GB - 12 GB RAM - Windows 11.

What it does: analyses bug descriptions, suspect files/functions and inter-module
communication logs, and **suggests** changes as diffs you review. It cannot build, flash
or run anything - you still build in CubeSuite+/CodeWarrior and flash over JTAG/SWD.

---

## Files in this folder

| File | Copy to |
|---|---|
| `continue\config.yaml` | `%USERPROFILE%\.continue\config.yaml` |
| `continue\rules\firmware-knowledge.md` | `%USERPROFILE%\.continue\rules\firmware-knowledge.md` |
| `setup.bat` / `setup.ps1` | One-click installer + test (run from this folder) |
| `update.bat` | Copy the latest config/rules/settings only (no installs, no downloads) |
| `continue\.continueignore` | Files Continue never reads (build output, binaries) -> `%USERPROFILE%\.continue\` |
| `vscode\tasks.json` | VS Code user task "Firmware: cppcheck current file" -> `%APPDATA%\Code\User\` |
| `tools\capture-log.bat` | Save a UART log from the board with timestamps |
| `tests\` | Test questions + runner to compare rules/models |
| `SETUP.md` | (this guide - keep anywhere) |

Nothing is added to the firmware repository.

---

## Quick setup (recommended)

1. Copy the whole `Coding-Assistant` folder to the laptop.
2. Double-click **`setup.bat`**. It runs `setup.ps1`, which:
   - installs **Ollama** and **VS Code** with winget if they are missing,
   - sets the Ollama memory settings (flash attention, q8 KV cache, keep model loaded 30 min),
   - restarts Ollama (local only, 127.0.0.1),
   - downloads **qwen2.5-coder:7b-instruct-q3_K_M** (~3.8 GB),
   - installs the **Continue** extension and warns about other AI extensions,
   - downloads the Plan/search model **qwen3.5:4b** (~3.3 GB, skip with `-SkipSearchModel`) and installs **cppcheck**,
   - copies `config.yaml` and the knowledge file into `%USERPROFILE%\.continue` (backs up an old config,
     never overwrites existing knowledge notes),
   - turns off VS Code + Continue telemetry (backs up settings.json),
   - checks free GPU memory, loads the model at 16k context and prints **GPU fit and speed**.
3. Read the SUMMARY at the end. Aim for **100% on GPU**. If not, quit game launchers/browsers and run it again.
4. Open VS Code -> your firmware folder -> Continue icon -> model **Qwen3.5 4B (Chat + Plan)**, mode **Chat** -> attach code with Ctrl+L or `@` -> type `/`.

Safe to run again at any time. After changing `config.yaml` or the rules, double-click **`update.bat`** instead (copies files only, no downloads), then Continue -> Main Config -> Reload. The manual steps below do the same thing by hand.

---

## Manual setup

## 1. Install Ollama (model server)

1. Download and install **Ollama for Windows** from https://ollama.com/download
2. Do **not** sign in to an Ollama account and do **not** use models whose name ends in `-cloud`.
   Only local models keep the code on the laptop.
3. Set two settings that make long context fit in 6 GB VRAM. Open **PowerShell** and run:
   ```powershell
   setx OLLAMA_FLASH_ATTENTION 1
   setx OLLAMA_KV_CACHE_TYPE q8_0
   ```
4. Quit Ollama (right-click the llama icon in the system tray -> Quit) and start it again
   from the Start menu so the settings take effect.
5. Do **not** set `OLLAMA_HOST`. By default Ollama only listens on `127.0.0.1` (this laptop).

## 2. Download the model

We use the **Q3** build of Qwen2.5-Coder 7B (3.8 GB). The default Q4 build (4.7 GB) did not fit
fully on a 6 GB laptop GPU that also drives the screen and ran 16% on the CPU (much slower input reading).

In PowerShell:
```powershell
ollama pull qwen2.5-coder:7b-instruct-q3_K_M
ollama list                      # should show qwen2.5-coder:7b-instruct-q3_K_M (~3.8 GB)
ollama run qwen2.5-coder:7b-instruct-q3_K_M "Write a C macro that sets bit 3 of a register."
```
Type `/bye` to exit the test chat.

## 3. Install VS Code + Continue

1. Install **VS Code** (https://code.visualstudio.com) if it is not installed.
2. In VS Code: Extensions (Ctrl+Shift+X) -> search **Continue** -> install the extension
   published by **Continue**.
3. When Continue opens, **skip / do not sign in** to Continue Hub. The local config is all you need.

## 4. Copy the config files

In PowerShell (adjust the source path to where you saved this folder):
```powershell
$src = "C:\path\to\Coding-Assistant\continue"
New-Item -ItemType Directory -Force "$env:USERPROFILE\.continue\rules" | Out-Null
Copy-Item "$src\config.yaml" "$env:USERPROFILE\.continue\config.yaml" -Force
Copy-Item "$src\rules\firmware-knowledge.md" "$env:USERPROFILE\.continue\rules\" -Force
```
Then in the Continue panel, open the config/assistant selector at the top, choose
**Firmware Assistant (Local)** and click **Reload** if shown.
Check the model selector shows **Qwen3.5 4B (Chat + Plan, local)** (default) and **Qwen2.5-Coder 7B Q3 (Edit mode, local)**.

## 5. Privacy checklist (do once)

- [ ] VS Code -> Settings (Ctrl+,) -> search `Continue: Telemetry Enabled` -> **uncheck**.
- [ ] VS Code -> Settings -> search `telemetry.telemetryLevel` -> set to **off**.
- [ ] Disable other AI extensions (GitHub Copilot, Codeium, Tabnine, etc.) - at least for the
      firmware workspace (Extensions -> extension -> **Disable (Workspace)**). They can read open files.
- [ ] Never change `apiBase` in config.yaml to anything other than `http://127.0.0.1:11434`.
- [ ] Do not paste firmware code into online chat tools (ChatGPT, Claude, etc.).
- [ ] Optional, strongest: after the model is downloaded, block **outbound** internet for
      `ollama.exe` in Windows Defender Firewall (Advanced settings -> Outbound Rules -> New Rule -> Program).
      Unblock only when you want to download a new model.
- [ ] Check your company policy allows a local AI tool on this code.

Note: Continue keeps a local history of sessions in `%USERPROFILE%\.continue` - it stays on the laptop.

## 6. Check GPU fit

**Before using the assistant, free the GPU:** on many gaming laptops the NVIDIA GPU also drives the
screen, so every open app takes VRAM. Fully quit (tray icon -> Quit) game launchers (Steam, Epic),
games, extra browsers and heavy apps. In testing this dropped GPU memory use from ~5.8 GB to ~0.7 GB.
Check with: `nvidia-smi --query-gpu=memory.used,memory.total --format=csv` (aim for under ~1000 MiB).

If the laptop has integrated graphics (e.g. the HP Victus has AMD Radeon 740M), set the GPU mode to
**Hybrid** in the vendor app (HP OMEN Gaming Hub / Lenovo Vantage) so the desktop runs on the
integrated GPU and the NVIDIA GPU stays free for the model.

1. Open the firmware folder in VS Code (File -> Open Folder).
2. Ask Continue anything about an open file.
3. While it answers, in PowerShell run: `ollama ps`
   - **PROCESSOR = 100% GPU** -> perfect.
   - Shows a CPU/GPU split (e.g. `20%/80% CPU/GPU`) -> it will be slow. Open
     `%USERPROFILE%\.continue\config.yaml`, change `contextLength: 16384` to `12288`
     (or `8192`), save, reload Continue and check again.
4. With only 12 GB RAM, close the browser and other heavy apps during long analyses.

---

## Daily use

### Modes (dropdown under the chat box)
- **Chat** - default. The model only sees what you attach. Best for: "here are my suspect files".
- **Plan** - the model may search and read files in the repo itself (read-only). Use when you
  do not know where the problem is. Small local models are less reliable at this - check what it read.
- **Agent** - can edit files. Not needed for this workflow; if you use it, keep file-edit tools
  on "Ask first" in Continue's tool settings.

### Giving it context
- `@` + file name -> attach a whole file.
- Highlight code in the editor -> **Ctrl+L** -> adds just that code to the chat (saves context).
- Logs: open the log file in VS Code, highlight the relevant window around the failure, Ctrl+L.
  Trim long logs to the part around the problem - 16k context is roughly a few hundred lines
  of log plus 2-3 source files.

### Which model does what
- **Qwen3.5 4B (default):** Chat, slash commands, reviews, bug analysis, Plan-mode search.
- **Qwen2.5-Coder 7B Q3:** Edit mode (Ctrl+I) and Apply - picked automatically.
- Syntax errors: use VS Code's red underlines and cppcheck - AI models miss them.

### Best way to change code: Edit mode (exact lines only)
1. **Select the exact lines** you want changed (e.g. the I2C start block).
2. Press **Ctrl+I** and type the instruction (e.g. `print a log when start succeeds`).
3. Continue changes **only the selected lines** and shows the diff in place -> **Accept** / **Reject**.
4. **Ctrl+S** to save.
No Apply merging, no wrong line numbers, nothing outside the selection is touched. Use Chat (below) for
questions, analysis and changes across several places.

### Getting exact line numbers in Chat
Select the code and press **Ctrl+L** instead of attaching the whole file with `@`. Continue then sends
the line range (e.g. `main.cpp (106-113)`) and the answer can give exact lines.
**Check before sending:** the code chip must appear in the chat box, and "1 context item" under your
message. If no code is attached, the assistant is told to refuse instead of guessing.

### Applying suggested changes
Answers show changes as diffs/code blocks. Click **Apply** on a code block -> Continue shows the
change in the file as a diff -> **Accept** or **Reject** each part. Then build in
CubeSuite+/CodeWarrior and test on the board as usual. Use git/SVN to undo if needed.

### Slash commands (type `/` in the chat)
| Command | Use for | Example |
|---|---|---|
| `/analyze-bug` | Bug description + suspect files/functions (log optional) | `@hdmi_ctrl.c @audio_route.c /analyze-bug Audio drops after switching input from TV ARC to Blu-ray` |
| `/analyze-comm` | Log of communication between modules + sender/receiver code | highlight log, `@dsp_comm.c @main_cmd.c /analyze-comm DSP stops responding after zone 2 power on` |
| `/implement-spec` | Implementation description -> plan + diffs in existing files | `@zone_ctrl.c /implement-spec Add mute ramp of 200 ms when zone 2 turns off` |
| `/review-change` | Review a diff or highlighted code before you build | highlight changed function, `/review-change` |
| `/hw-test-plan` | Hardware test steps for a change | `/hw-test-plan for the mute ramp change above` |
| `/remember` | Draft knowledge notes from the session | at the end of a session: `/remember` |
| `/add-log` | Add a debug print using the project's own print function | select a spot, Ctrl+L, `/add-log print cmd id and length` |
| `/init-knowledge` | Draft project overview notes from key files | `@main.c @comm.c /init-knowledge` |

### Searching the whole repo (Plan mode, experimental)
1. Model **Qwen3.5 4B (Chat + Plan, local)** (default); mode dropdown -> **Plan**.
2. Ask without attaching files, e.g. `Where is the I2C master initialised and which files would change to add SPI? Search before answering.`
3. It searches and reads files itself (read-only). Check which files it opened.
4. Switch back to **Chat** to discuss changes, or select the lines and use Edit mode (Ctrl+I) to make them.
Only one model fits on the GPU at a time - switching takes a few seconds.

### Check code before building (cppcheck)
Open the changed file -> **Terminal -> Run Task... -> Firmware: cppcheck current file**.
Findings appear in the Problems panel (undefined names, out-of-bounds, uninitialised variables...).
It does not replace the CubeSuite+/CodeWarrior build, but catches many mistakes in seconds.

### Capturing a UART log
Double-click `tools\capture-log.bat` (or run `tools\capture-log.bat -Port COM5 -Baud 115200 -Name zone2`).
Lines are saved with timestamps to `%USERPROFILE%\fw-logs\`. Use `-Hex` for binary frames.
Open the log in VS Code, select the part around the failure, Ctrl+L, then `/analyze-comm`.

### Knowledge notes (the assistant's memory)
The model itself never learns. Its "memory" is
`%USERPROFILE%\.continue\rules\firmware-knowledge.md`, which is sent with every request.
0. First time: run `/init-knowledge` on 2-3 key files (main, communication, a driver) and fill the template sections.
1. At the end of a useful session, run `/remember`.
2. **Check every line** - only keep facts you know are correct.
3. Paste them under the right heading in `firmware-knowledge.md` and save.
4. Keep the file short (under ~150 lines); remove outdated notes. It uses context space on every request.

---

## Testing rules and models (for tuning)
`tests\run-tests.py` sends fixed test questions to the local model with the same rules as Continue,
checks the answers automatically and writes `tests\results\report-<time>.md`.
```
pip install pyyaml
python tests\run-tests.py --repo "C:\Users\<you>\MyProjects\RL78"
python tests\run-tests.py --models qwen2.5-coder:7b-instruct-q3_K_M,qwen3.5:4b --repo ...
```
Run it after every rule change or when trying a new model - compare the pass counts.
Test cases (`tests\test-cases.json`): correct small change (T1), refuse without code (T2), no invented
driver names (T3), ISR review finds volatile + overflow (T4), log analysis finds a checksum bug (T5).

---

## Troubleshooting

| Problem | Fix |
|---|---|
| "model not found" | `ollama list` - the name in config.yaml must match exactly (`qwen2.5-coder:7b-instruct-q3_K_M`). |
| No response / connection error | Ollama is not running - start it from the Start menu. |
| Very slow answers | Check `ollama ps` (must say 100% GPU); quit game launchers/browsers; then lower `contextLength`; attach less code. |
| Answer ignores part of a long log/file | Context full - trim the log, attach only the relevant functions with Ctrl+L. |
| Config error in Continue | YAML indentation was changed - re-copy `config.yaml` from this folder. |
| Slash commands missing | Wrong config selected - choose **Firmware Assistant (Local)** in the selector and reload. |
| Answers invent functions | Attach the real file; ask it to mark ASSUMPTIONs; never apply unverified changes. |
| Apply says "Create file" | The answer used a wrong path - do NOT click it. Re-ask with the code selected (Ctrl+L). |
| Change removed a commented-out line | Reject that part of the diff; use Edit mode (Ctrl+I) on the exact lines. |
| Rewrites the whole file | Use Edit mode (Ctrl+I) on a selection, or run update.bat to get the latest rules and Reload. |

## Limits to keep in mind
- A 7B model is a strong helper, not a senior engineer - verify every suggestion, especially
  timing, ISR and race-condition fixes.
- It only sees what fits in ~16k tokens per request; give it the right files.
- It cannot build, flash or observe the hardware - your JTAG/SWD testing is the ground truth.
