# 0108. README GIFs: implementation details

- **Status:** Accepted
- **Date:** 2026-11-28
- **Requirement IDs:** SC-06, SC-08

## Context

ADR-0099 settles the README's seven scenario GIFs: vhs v0.12.1 (pinned image) for D1, D3, D5 and D6, Playwright 1.64.1's video for D2, D4 and D7, ffmpeg from the vhs image, `make demo-gifs` (`deploy/demo/media.sh`), the leak checks, at most 2 MB and 20 s per GIF, and the clean-up. Building it (task readme, ADR-0093) met four points that do not work as written and left details open:

- At `Set Width 960` and `Set FontSize 16` a vhs terminal has about 87 columns. The scenarios' per-second lines are 110–190 columns (D6's are the widest), and `demo-traffic probe` prints both the `consumer-plan` and `tenant-ceiling` items of `RateLimit` and `RateLimit-Policy`, about 190 columns. Every line wrapped once or twice.
- At a 960×540 viewport the Playground's results are below its forms, and only two of D2's three tenant cards fit side by side.
- Playwright's video (VP9, 25 fps) carries encoding noise in every frame: frame-to-frame differences of 1–6 levels on a static page. With ADR-0099 §3's one-pass conversion every frame became a whole new GIF frame: D2's 30 s scene was 3.1–4.4 MB at 128 colours, and 2.1 MB at 64 colours and 10 fps, so it failed the 2 MB rule after both retries.
- vhs's `.ascii` capture holds the screen at each tape command only. Lines that scroll past between two commands (most of a 60 s scenario) never reach it, so a leak check on it alone would not see them.

Accepted ADRs are not edited, so the choices are recorded here. No leak-check pattern, size or length limit of ADR-0099 is loosened.

## Decision

1. **Terminal geometry per tape** (amends ADR-0099 §3's `Width 960`, `Height 540`, `FontSize 16`): `FontSize 11`, `Padding 16`, and per tape the narrowest width whose columns hold its widest line, 16:9 where it fits: D1 960×540, D3 and D5 1200×675, D6 1400×560 (35 rows, enough for its summary). `PlaybackSpeed` per tape keeps each GIF under 20 s: D1 1.5, D3 4.0, D5 3.0, D6 4.5. The other settings are ADR-0099's (`Framerate 12`, `TypingSpeed 40ms`, theme `Builtin Dark`).
2. **`demo-traffic probe --policy <name>`** prints only that policy's items of `RateLimit` and `RateLimit-Policy` (default: every item, as before); D1's tape uses `--policy consumer-plan`, so its lines are about 110 columns. Unit-tested (`TestPolicyItems`, and in `TestRunNoLeak` with the no-leak check).
3. **The whole output is leak-checked.** Each tape defines, hidden, a bash function `demo-traffic` that runs the real binary and `tee`s its stdout and stderr to `<scene>.log` in the work folder; what the terminal shows does not change. `media.sh` checks both the `.ascii` capture and the `.log` for ADR-0099 §4's patterns plus the service client's secret itself, and for D7 the background scenario's output too.
4. **Tapes wait for the prompt** with `Wait@<timeout> /^\$$/`. vhs v0.12.1's `Wait+Screen` reads the screen from the top of its buffer once output has scrolled, so a pattern in the last lines never matches.
5. **UI viewports** (amends ADR-0099 §3's 960×540): 1280×720 for D4 and D7, 1440×810 for D2 (three 22rem cards beside the navigation), video at the viewport's size; the conversion scales every video to the GIF's 960 px. D2's spec scrolls the results into view after pressing D2.
6. **Conversion in two passes, with mpdecimate for videos** (amends ADR-0099 §3's filter): pass 1 makes the palette from the cut (`palettegen=max_colors=128`), pass 2 applies it (`paletteuse=dither=bayer`); the filter chain is `setpts=PTS/<speed>,fps=12` and, for videos, `mpdecimate,scale=960:-1:flags=lanczos`, with variable frame durations (`-fps_mode vfr`) and `-t 20`. mpdecimate keeps a frame only when the page changed, so the video's noise no longer adds frames; the GIF's timing is unchanged. A UI scene's speed-up is (end − start) ÷ 19.5 s, at least 1. ADR-0099's retries stay, with one more (§7).
7. **2 MB is 2,000,000 bytes**, the stricter reading; `media.sh` prints each size in bytes and decimal MB. **A third retry, at 32 colours and 10 fps**, follows ADR-0099's two (64 colours, then 64 colours and 10 fps) before a scene fails. A scrolling terminal changes the whole screen with every line it prints, so a terminal GIF's size follows its colours, not its frame rate: D6's raw GIF (2.30–2.33 MB, 467 frames) was 2.11–2.14 MB at 64 colours with 12 or 10 fps, and 1.78 MB at 32 colours, which still renders the grey text on the dark theme cleanly. The limits themselves do not change.
8. **Scene marks.** The fixture `scene` (`web/e2e/media/scene.ts`) opens the recorded page itself and takes its clock before opening it, so the start it writes is never earlier than the real one and the cut never shows the login form. A spec calls `scene.start()` after the login and may call `scene.end()` before tidying up; D2 then stops its Playground run, so the next scene meets no Playground load. The fixture saves `test-results/media/<scene>.webm` and `<scene>.scene` (start and end in seconds), which `media.sh` reads.
9. **D2's scene is 30 s of the 60 s run.** The whole run, ending on each card's whole-run line with its p99, was 2.0–2.95 MB at 64 colours with any frame rate (one changed frame per second of the run, about 32 KB each), so it cannot meet 2 MB at 960 px. The README cites verify-m8's d2.1 for the quiet tenants' p99.
10. **D7's key.** `media.sh` starts `make demo-d7`'s scenario (no `BLOCK`) in the background, reads the leaked key's ID from its `heavy hitters: key #N of free-co-partner is #…` line (at most 60 s) and passes it as `MEDIA_D7_KEY_ID`; the spec picks that key's row by its API key column and blocks it with a note.
11. **"The demo runs"** (ADR-0099 §3's "getDemo 200"): the control plane's container carries `spillway.demo=true` and `GET /api/v1/demo` without a token answers 401 (with demo mode off it answers 404 before authentication, SC-08). An authenticated `getDemo` would need the service secret in the host shell. The script refuses to run while `make demo-share` is active.
12. **The demo is reset around the UI scenes**: `make demo-reset` before each UI scene and after the last (also after a failure), so a scene never meets an earlier scene's policy, key, block or heavy hitter, and the demo ends at its seed. Resetting only before the first UI scene failed D7 in 3 of 3 full runs: D2's Playground flood (a `free-co` playground key, about 15,300 denials) stayed above D7's key in Throttling's 15-minute heavy hitters, so the spec's check that the leaked key is on top failed. Heavy-hitter windows live in the demo database, which the reset drops. After a failure the script also switches both faults off (`make demo-fault-clear`'s path).
13. **Recorder hygiene.** Any console message or page error fails a UI spec (its text redacted for the patterns); an API key in any response body but Keycloak's token endpoint fails it; the screen check runs at every step and every second of a wait. `playwright.config.ts` ignores `media/**`, so `make test-e2e` and CI never run the media specs; `playwright.media.config.ts` sets the project `media`, no retries, and a 240 s test timeout (a scene is up to a minute plus its waits).

## Measured (2026-11-28, laptop, against `make demo`)

`make demo-gifs`, seven full runs. Run 1 failed D6's size (2,128,580 bytes after ADR-0099's two retries; before §7's third retry and D6's 560 px height). Runs 2–4 recorded D1–D6 inside the limits and failed D7 each time (the heavy-hitter order of §12, with one reset only). Runs 5–7, the committed scripts: **3 of 3 PASS**, every leak check clean.

| GIF | Size in run 7 (committed) | Runs 5–7 | Length | Retries used |
| --- | --- | --- | --- | --- |
| `d1-fair-limits.gif` (960×540) | 280,439 B | 0.28 MB each | 15.3 s | none |
| `d2-noisy-neighbour.gif` (960×540) | 1,450,785 B | 1.45–1.97 MB | 19.4 s | 64 colours in runs 5 and 7 |
| `d3-distributed-accuracy.gif` (1200×675) | 692,092 B | 0.65–0.74 MB | 18.5–18.8 s | none |
| `d4-safe-rollout.gif` (960×540) | 1,469,550 B | 1.35–1.47 MB | 18.2 s | none |
| `d5-redis-failure.gif` (1200×675) | 1,036,692 B | 1.01–1.04 MB | 19.2–19.5 s | none |
| `d6-upstream-protection.gif` (1400×560) | 1,813,150 B | 1.77–1.81 MB | 18.7–18.9 s | all three, 32 colours |
| `d7-leaked-key.gif` (960×540) | 753,617 B | 0.74–0.80 MB | 14.8 s | none |
| **All seven** | **7,496,325 B (7.5 MB)** | 7.36–7.92 MB | | |

Frames of every committed GIF were extracted (ffmpeg from the vhs image) and looked at: no key, token, JWT, password or login form; keys appear as IDs and keyed digests only. The GIFs carry no comment or metadata block (only the `NETSCAPE2.0` loop extension). A run takes about 13 minutes, three `make demo-reset`s included.

## Consequences

- Every terminal line in the GIFs is readable on one line; D5's and D6's GIFs are wider than 960 px and GitHub scales them to the page.
- `make demo-gifs` records all seven GIFs inside ADR-0099's limits, and the leak checks see every line a terminal scene printed.
- The D2 GIF shows the first half of the run; its p99 claim rests on verify-m8.

## Alternatives considered

- **Shorter scenario lines in `demo-traffic`** — changes what `make demo-dN` prints for everyone, for a recording.
- **A `sed` or `cut` in the typed command** — shows noise to the viewer, or hides part of the answer.
- **Screenshots instead of video for UI scenes** — lossless and small, but ADR-0099 chose Playwright's video and the video shows the clicks.
- **A denoise filter** (`hqdn3d`) — kept every frame; mpdecimate drops the frames that only differ by noise.
