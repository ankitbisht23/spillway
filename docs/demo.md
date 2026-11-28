# Live demo script

How to show Spillway to someone: boot the demo, run the seven scenarios D1–D7, share a live link if you want one, then reset or clean up. At the end there is a shot list and narration for the 3–4 minute walkthrough video (D1, D2, D4, D5), which you record yourself (SC-07).

The demo is described in [design.md, Showcase](design.md#showcase) (scenarios D1–D7, SC-01 – SC-09) and built by ADR-0093 – ADR-0108. Every number below was measured on the laptop (Apple M4 Pro, Docker Desktop with 14 CPUs and 8.3 GB). Each "verify-m8" number comes from `make verify-m8`, which ran 3 of 3 full runs PASS with all 73 checks each time (ADR-0106; [README, verify-m8 results](../README.md#verify-m8-results)). Each "dry run" number comes from the run of this script on 2026-11-28 that checked every command here. The one exception is `make demo-share` itself, which publishes the demo; `make demo-share-test` checked its path instead. Your terminal will show slightly different numbers. The rules behind them do not change.

Contents: [Before the audience](#before-the-audience) · [Run of show](#run-of-show) · [Opening](#opening) · [D1](#d1-fair-limits-by-plan) · [D2](#d2-noisy-neighbour) · [D3](#d3-distributed-accuracy) · [D4](#d4-safe-rollout) · [D5](#d5-redis-failure) · [D6](#d6-upstream-protection) · [D7](#d7-leaked-key) · [Closing](#closing) · [Between audiences](#between-audiences) · [A live link](#a-live-link-make-demo-share) · [Clean-up](#clean-up) · [Troubleshooting](#troubleshooting) · [Walkthrough video](#walkthrough-video-sc-07) · [README GIFs](#regenerating-the-readme-gifs)

## Before the audience

### Machine

- **Docker** with about 8 GB of memory for its VM (Docker Desktop: Settings → Resources), plus Go, `make` and `git` ([setup.md](setup.md) Steps 1 and 2). The demo adds about 330 MB to the dev stack (ADR-0094 §2).
- **macOS: turn AirPlay Receiver off** (System Settings → General → AirDrop & Handoff). It listens on 5000 and 7000, and Redis Cluster needs 7000–7005.
- **Free ports.** Every port in [ports.md](ports.md) must be free, including the demo proxy's **8888**. Run the `lsof` line in [ports.md, Before `make dev`](ports.md#before-make-dev). If it prints nothing, every port is free.
- **No kind cluster.** kind and compose never run together because of memory. If `make kind-up` ran earlier, run `make kind-down` first.
- Close heavy apps. The host and Docker VM sometimes stall (see [Troubleshooting](#troubleshooting)), and a loaded machine stalls more.

### Boot and warm up (about 10 minutes before)

```sh
make demo
```

This starts the dev stack in demo mode: `DEMO_MODE=true`, the seeded `spillway_demo` database, gateway-1 … gateway-3 in managed mode behind toxiproxy, the base-load service at 258 rps, the demo Grafana and Caddy on 8888. It ends by printing the URLs. On a machine that already holds the images it took **39 s** in the dry run. A first build on a new machine also downloads and compiles everything, so do that the day before. Running `make demo` again on a running demo recreates only what changed.

Run `make demo-reset` (46 s in the dry run) so you start from the seed, with no policy, block or heavy hitter left from a rehearsal.

### Screens to open

| Window | URL | Logged in as |
| --- | --- | --- |
| Terminal, large font, at least 190 columns wide (D5's and D6's lines are wide) | the repository | — |
| Browser window A | <http://localhost:8080/playground> | `test-viewer` |
| Browser window B (a private window or another profile, so the sessions stay apart) | <http://localhost:8080/policies> | `test-admin` |
| Browser tab C | <http://localhost:8888/grafana/> (the **Spillway / Demo** dashboard, no login) | anonymous |

Locally, both test users log in with the dev realm's public test password `dev-only-not-secret` ([setup.md](setup.md) Step 4). During a share it is different (see [A live link](#a-live-link-make-demo-share)). Keycloak's SSO session lasts 30 minutes when idle, so log in again shortly before you start.

### Rules on screen

- **Never show a key, token or secret.** Every command here names keys by ID only (`key #33`). The Playground never receives a key (UI-07), and Throttling shows a key's ID and digest only. Do not open **Consumers & keys → Issue key** or **Rotate**, which show a new key once. Do not open the browser's developer tools (requests carry the bearer token). Do not print `.env.local`, `.env.demo` or the environment.
- Demo keys expire within 30 minutes (SC-08), and the base load renews its own.

### Pre-flight check (1 minute)

- `make demo` printed `demo: up in … s`, and the Playground entry shows in the navigation (it appears only in demo mode).
- The Demo dashboard shows **Replicas 3** and three tenants on *Allowed per tenant*, with nothing on *Denied per tenant* (the base load stays under every limit).
- Window B, Playground → **Faults**: both switches read **off**. If not, run `make demo-fault-clear`.

## Run of show

About 15 minutes for all seven scenarios, or about 9 minutes for D1, D2, D4 and D5 alone. Each `make demo-dN` stops the base load, runs base load plus the scenario in the foreground with one line per second and a summary, then starts the base load again, also after Ctrl-C (ADR-0096 §1).

| Segment | You run or click | Scenario length | Wall time in the dry run |
| --- | --- | --- | --- |
| Opening | Demo dashboard | — | 1 min |
| D1 | `make demo-d1`, or Playground → D1 | 60 s | 94 s |
| D2 | Playground → D2 (window A), or `make demo-d2` | 60 s | 99 s |
| D3 | `make demo-d3` | 60 s | 95 s |
| D4 | Policies → shadow → report → promote → History roll back (window B), or `make demo-d4` | 90 s scripted; about 3 min by hand | 125 s |
| D5 | `make demo-d5`, or Playground → Faults → Redis cut (window B) | 45 s | 80 s |
| D6 | `make demo-d6` | 70 s | 104 s |
| D7 | `make demo-d7`, then Throttling → Block key (window B) | 60 s (`BLOCK=1`: until blocked) | 95 s, or 42 s with `BLOCK=1` |
| Closing | — | — | 1 min |

Wall time includes about 30 s of stopping and restarting the base load around each scenario.

## Opening

**Show:** tab C, the Demo dashboard.

**Say:** "This is Acme API, a mock orders API behind Spillway. There are three gateway replicas sharing one Redis Cluster limiter, and three tenants on free (10 requests a second), pro (100) and enterprise (1,000) plans. A simulator sends 258 requests a second of normal traffic, all under every limit, so nothing is denied yet. Each scenario adds one thing on top for about a minute and proves a requirement."

Point at **Replicas 3**, *Requests per replica* (an even split, because the simulator balances round robin), and *Allowed per tenant*.

## D1 Fair limits by plan

**Run** in the terminal:

```sh
make demo-d1
```

Or, in window A: Playground → **Run a scenario** → **D1 Fair limits by plan** (the same shape on the Playground's own consumers).

**The viewer sees:** `free-co-mobile` sends 30 rps on `orders`, three times its plan. From the second second it gets `2xx 10  429 20` every second. `pro-co-mobile` sends 50 rps and gets `2xx 50  429 0`. Every 5 s the latest headers print:

```text
free-co-mobile latest 429: RateLimit: "consumer-plan";r=0;t=2, … | RateLimit-Policy: "consumer-plan";q=10;w=1, … | Retry-After: 1
pro-co-mobile latest 200: RateLimit: "consumer-plan";r=199;t=1, … | RateLimit-Policy: "consumer-plan";q=100;w=1, … | Retry-After: -
```

The last line is `D1: free-co-mobile admitted 619 of 1800 (10.3/s against its 10/s, burst 20) … pro-co-mobile admitted 3000 of 3000, 0 × 429`. In the Playground, each tenant card shows the same headers verbatim and a token-bucket meter that empties for free-co.

**Say:** "Same route, same moment, two plans. The free tenant is held at exactly 10 a second after its burst of 20, and every refusal is a 429 with standard `RateLimit` headers and `Retry-After`, so a client knows when to come back. Pro never notices."

**Proves:** RL-03, RL-08, RL-25. verify-m8: free held at 300 × 2xx in 30 s (10.0/s), pro 0 × 429 of 2,250, and 0 of 3,600 answers had a wrong header.

**If it goes wrong:** `the demo is not running` means you should run `make demo`. The free key's first second admits more than 10 (29 in the dry run: its burst of 20 plus the rate). That is expected.

## D2 Noisy neighbour

**Click** in window A (`test-viewer`): Playground → **Run a scenario** → **D2 Noisy neighbour**, then scroll to **Results**.

Or run `make demo-d2`. The flood runs from 15 s to 45 s, so you see the quiet tenants before, during and after it.

**The viewer sees:** three cards. `free-co` floods `orders` at 500 rps, 50× its plan, and its chart is almost all *denied (429)*. `pro-co` (50 rps) and `enterprise-co` (100 rps) are all *allowed*, with the same latency as before. In the terminal form, during the flood, the 5 s lines read `free-co-mobile … 429 98.0% p99 1.6 ms | pro-co-mobile … 429 0.0% p99 2.5 ms | enterprise-co-mobile … 429 0.0% p99 2.7 ms`. On tab C, *Denied per tenant* rises for free-co only, and *p99 per tenant* stays flat for the other two.

**Say:** "One tenant goes rogue at fifty times its plan. Only that tenant is throttled. The others' answers and their p99 latency don't move, because each tenant has its own counters and the gateway answers a denial itself, without calling the upstream."

**Proves:** RL-05, NFR-15. verify-m8: the quiet tenants' p99 with the flood on ÷ off (median of 20 slot pairs) was 0.695–0.821, against a rule of < 1.10. Every quiet answer was 2xx, and the noisy tenant got ≥ 97.58% 429 in every slot with the flood on.

**If it goes wrong:** a Playground error `429 … Retry-After` means a run cap was hit. Locally every browser shares one client address, so only **one Playground run at a time** is allowed across all your windows (ADR-0103 §7). Press **Stop** on the other run, or wait the seconds it names.

## D3 Distributed accuracy

**Run:**

```sh
make demo-d3
```

**The viewer sees:** `pro-co-mobile` sends 200 rps on `payments` against its 100/s limit, round robin over the three replicas. After the first second's burst, every line reads `admitted 100/s (limit line 100/s)  429 100 | gateway-1 33  gateway-2 33  gateway-3 34`. At the end comes the accuracy summary on Redis time:

```text
D3 accuracy (ADR-0021, Redis time): … 1s: most 201 (bound 300), 10s: most 1199 (bound 1200), 1m0s: most 6199 (bound 6200); over-admission 0
```

**Say:** "Three replicas, one limit. No replica knows what the others admitted, but they share the counter in Redis, so together they admit exactly 100 a second, a third each. Over every window, a second, ten seconds or a minute, nothing is admitted above the limit."

**Proves:** RL-11 – RL-14. verify-m8: zero over-admission on Redis time. The most admitted per window was 201 of 300 allowed (1 s), 1,194–1,199 of 1,200 (10 s) and 6,193–6,199 of 6,200 (1 min).

## D4 Safe rollout

**Click** in window B (`test-admin`). This is the path the README's D4 GIF records (ADR-0099, ADR-0102 §1):

1. **History**: note the newest version's number (version *N*).
2. **Policies** → **New policy**. Fill in: *Name* `orders-guard`, *Level* `route`, *Routes* `orders`, *Key template* `{consumer}`, *Algorithm* `gcra`, *Failure mode* `fail_open`, *Mode* `shadow`, *Limit 1*: *Rate* `50`, *Period* `1s`, *Burst* `50`. Press **Create policy**.
3. **review and publish** → read the diff → *Change note* `D4: orders-guard in shadow` → **Publish revision …**. It shows *Published version N+1*.
4. Wait about 40 s so Prometheus has shadow decisions to report. Then **Policies** → `orders-guard` → **Shadow report** → *Window* `15m`. It shows *Would deny (shadow)* above 0, and one key's row, `enterprise-co-web`. If it is still empty, switch the window to `1h` and back to `15m` to fetch it again.
5. **Promote to enforce** → **review and publish** → note `D4: promote orders-guard to enforce` → **Publish revision …**.
6. **History** → **Version N** → **Roll back to version N**. The dialog lists `removed policy orders-guard`. Note `D4: roll back to version N` → **Roll back to version N**. Policies no longer lists `orders-guard`.

Or run `make demo-d4`, which does the same through the API on a fixed clock: shadow at 0 s, report at 40 s, promote at 45 s, roll back at 75 s.

**The viewer sees** (`make demo-d4` dry run): `D4 shadow: version 2 applied on gateway-1, gateway-2, gateway-3 0.11 s after the publish`. At 40 s it prints `D4 shadow report (15 min): 3489 would-be denials … enterprise-co-web, key #33: 3145 would-be denials`, then the promote and the rollback, each applied in 0.11 s. The summary reads `enterprise-co-web … shadow 0 × 429, enforce 2692 × 429, after the rollback 0 × 429`, and the other tenants get 0 × 429 throughout. On tab C, *Limiter mode per policy* shows `orders-guard` in shadow, then enforce, and *Denied per tenant* rises for enterprise-co only while it enforces.

**Say:** "A stricter limit doesn't go straight to production. In shadow mode it decides but never rejects, and the shadow report tells me who it would hit: one consumer, the enterprise web client at 140 requests a second. If I accept that, I promote it, and it reaches all three replicas in about a tenth of a second. If I regret it, I roll back to the previous version from History. Every step is a versioned, audited publish."

**Proves:** RL-26, UI-01, CP-04. verify-m8: each publish was applied on all three replicas in 0.01–0.11 s. There was no 429 in shadow, and the shadow report named only `enterprise-co-web`. In enforce, 64.29% of `enterprise-co-web`'s `orders` answers were 429 and nobody else got one. There was no 429 after the rollback, and there were 3 of 3 audit records.

**If it goes wrong:** if `orders-guard` already exists, an earlier run left it. Roll back from History to the version before it, or run `make demo-reset`. A conflict message on promote means the policy is consumer level. It must be **route** level (ADR-0102 §1). An empty report needs more time: the base load gives `enterprise-co-web` 140 rps, so it fills within a minute.

## D5 Redis failure

**Run:**

```sh
make demo-d5
```

Or by hand from window B: Playground → **Faults** → *Redis cut (D5)* → **Switch on** (optional note) → **Switch on**. Watch tab C, then **Switch off** the same way. The make targets do the same thing through the same audited endpoint: `make demo-fault-redis ON=1`, then `make demo-fault-redis ON=0`.

**The viewer sees** (`make demo-d5`): at 10 s, `redis-cut: on: the demo gateways' Redis traffic is black-holed at toxiproxy`. Then every line reads `[Redis cut] catalog 2xx 100 503 0 | payments 2xx 0 503 10 | orders admitted per replica: gateway-1 33, gateway-2 33, gateway-3 34 (degraded line 33/s)`. At 30 s, `redis-cut: off`, and everything is back to normal. The summary reads `catalog 100.00% 2xx (fail-open), payments 100.00% 503 (fail-closed)`, orders 33.0/s on each replica, and `100.00% of the answers due 5–15 s after the cut decided by Redis again`. On tab C, *Refused otherwise per tenant* shows `fail_closed` (the base load's payments), *Limiter mode per policy* shows `fail_open` and `fail_closed` decisions, *Limiter backend and Redis errors* shows the timeouts, and *Allowed per tenant* barely moves.

**Say:** "Now Redis disappears completely: every packet to it is black-holed. Each policy has a declared failure mode. The catalog fails open and keeps serving. Payments fails closed and answers 503, because there it's better to refuse than to over-admit. Orders degrades to a local limiter at a third of the limit on each of the three replicas, so together they still hold the plan's 100 a second. Nobody waits for Redis: each check gives up within its 5 ms budget. When Redis comes back, it decides again within seconds."

**Proves:** RL-22 – RL-24. verify-m8: catalog was 100.00% served (2,001 answers) and payments was 503 × 200. Orders ran at 32.9/s on each replica (limit ÷ 3), and 100.00% of each replica's Redis checks took ≤ 10 ms. Median latency was 1.0–1.1 ms during the cut, and Redis decided again after it.

**If it goes wrong:** if a switch stays **on** (for example after Ctrl-C at a bad moment), run `make demo-fault-clear`. A Playground fault switch answering 503 `toxiproxy has no proxy …` means the demo proxies are missing. Run `make demo-reset`, which creates them again if it has to.

## D6 Upstream protection

**Run:**

```sh
make demo-d6
```

Or switch *Upstream slow (D6)* on and off from the Playground's **Faults** in window B (`make demo-fault-upstream ON=1` / `ON=0`).

**The viewer sees:** at 10 s, `upstream-slow: on: every orders endpoint answers 4 s late (per-try timeout 2.5 s)`. By 20 s, `circuit: gateway-1 open, gateway-2 open, gateway-3 open | retries sent 447, budget_exhausted 320`. Then `half-open` near the end of the fault, and `closed` again after `upstream-slow: off`. The summary prints `D6 gateway-1: circuit opened 5.80 s after the fault, closed 0.79 s after it; retries sent 149, budget_exhausted 107; tightest budget window at 70%`. On tab C, *Upstream protection (D6)* shows the circuit state and the retries.

**Say:** "Now the orders service gets slow: four seconds per answer. Without protection, retries would pile onto a struggling service. Here the retry budget caps retries at about a fifth of the traffic, which is why `budget_exhausted` climbs, and the circuit breakers on all three replicas open so clients get a fast 503 instead of hanging. When the service recovers, the breakers probe half-open and close."

**Proves:** GW-13, GW-14. verify-m8: the breakers opened on every replica 5.8–6.8 s into the fault, and retries stayed within budget in every window (ADR-0101 §13). The circuits closed 0.8 s after the fault, and 100.00% of answers were 2xx again.

## D7 Leaked key

**Run:**

```sh
make demo-d7
```

**Then click** in window B (`test-admin`): **Throttling** → *Top throttled keys* → the row whose *API key* column is the ID the terminal printed (`heavy hitters: key #N of free-co-partner is #1 …`) → **Actions for …** → *Selected key* → **Block key** → note `D7: leaked key flooding orders` → **Block key**. The dialog confirms `… denies API key N`. Press **Close**.

To do it without the UI: `make demo-d7 BLOCK=1` blocks the key itself once heavy hitters show it, and times the block on each replica.

**The viewer sees:** a fresh `free-co-partner` key floods `orders` at 200 rps, 20× its plan: `2xx 10  429 190` each second. Within seconds the terminal prints `heavy hitters: key #7 of free-co-partner is #1 with 482 denied, 4.00 s after the flood started`, and Throttling (refreshed every 5 s) shows it at the top. Once the block is in, every line reads `2xx 0  429 0  403 200` until the scenario's 60 s are up. With `BLOCK=1` the dry run printed `block 1: key #14 denied (access-list entry #1); first 403 after gateway-1 0.05 s, gateway-2 0.05 s, gateway-3 0.05 s`.

**Say:** "A key leaks and someone hammers the API with it. The heavy-hitter view finds it among all keys within seconds, by key ID, never the key itself. One click blocks it. That's an identity change pushed to every replica, which refuses the key within a twentieth of a second, and the block is in the audit log with its note."

**Proves:** RL-21, RL-09, CP-20. verify-m8: the key was on top of heavy hitters after 1.0–5.0 s, and a block was answered 403 on every replica within at most 0.05 s, in each of 10 rounds.

**If it goes wrong:** if D2 ran in the last 15 minutes, its flood (a `free-co-mobile` or `free-co-playground` key) can rank above D7's key. Pick the row by the key ID the terminal printed, not the top row, or run `make demo-reset` before D7 (ADR-0108 §12). `make demo-d7` runs its full 60 s whether you block or not (only `BLOCK=1` ends it early), and the key expires within 30 minutes anyway.

## Closing

**Say:** "Everything you saw runs from three commands: clone, `make demo`, `make demo-d1`. Each scenario is also checked automatically: `make verify-m8` runs all seven with its own controlled load and judges each by the requirement it proves, 73 checks, and it passed 3 of 3 runs. The design, the decisions and the measurements are in the repository."

Show the README's [verify-m8 results](../README.md#verify-m8-results) if there is time.

## Between audiences

```sh
make demo-fault-clear   # both faults off (harmless when they are off)
make demo-reset         # back to the seed: 46–47 s in the dry run
```

`make demo-reset` switches both faults off, drops and re-seeds `spillway_demo`, restarts the demo gateways and the base load, and touches neither the dev database nor Redis (SC-01). It removes `orders-guard`, D7's block and every heavy-hitter window, and the demo's audit log goes with the database. Then reload the browser windows. The Playground issues fresh keys on its next run.

## A live link: `make demo-share`

To let someone use the demo from their own browser, publish it through one Cloudflare tunnel ([setup.md](setup.md) Step 6, ADR-0097, ADR-0105). This publishes the demo outside your machine, so do it only when you mean to.

1. Once: create `.env.demo` from `.env.example` with your own `KEYCLOAK_ADMIN_PASSWORD` and `DEMO_ADMIN_PASSWORD` (each at least 16 characters, not the dev value; [setup.md](setup.md) Step 8). For a stable link, also set `CLOUDFLARE_TUNNEL_TOKEN` and `DEMO_PUBLIC_URL` (Step 7). Never paste these values anywhere.
2. With the demo running:

   ```sh
   make demo-share        # quick tunnel: asks you to type "share", then prints a trycloudflare.com URL
   TUNNEL=named make demo-share   # or: your named tunnel at DEMO_PUBLIC_URL
   ```

3. Send the URL once the script prints `shared at`. Until then the link answers 502: the proxy stays stopped until the realm is hardened (ADR-0109). Visitors log in as `test-viewer` (dev password as above) and use the Playground: D1–D3 and their own traffic, server-side and capped. The Demo dashboard is at `<url>/grafana/` without a login. You log in through the **public URL** as `test-admin` with your `DEMO_ADMIN_PASSWORD`. While the share runs, localhost logins fail, every other test user is disabled, and the realm's dev client secrets are replaced.
4. During a share, the faults and `make demo-d1` … `make demo-d7` keep working. `make demo` and `make demo-reset` refuse to run.
5. Stop it:

   ```sh
   make demo-share-stop   # removes the tunnel, restores the localhost settings and the dev realm
   ```

`make demo-share-test` runs the whole share path against a stand-in tunnel that resolves nowhere, with throwaway passwords. It opens no tunnel, needs no `.env.demo` and takes about 2 minutes (2 min 10 s in the dry run). Use it to check the share without publishing anything. Never tunnel an admin port (8001, 8081), the gRPC stream (9090) or a gateway port.

## Clean-up

```sh
make demo-down
```

This stops a running share, switches both faults off, deletes the toxiproxy demo proxies, removes every demo container (label `spillway.demo=true`), runs `make dev` and checks that nothing of the demo is left (`demo-down: done`). Afterwards the stack is the dev stack with demo mode off, exactly as `make dev` leaves it, and every `/api/v1/demo/` path answers 404 (SC-08). The `spillway_demo` database stays in the Postgres volume until the next `make demo-reset` or a full reset (`docker compose down -v`).

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `make demo` fails on port 7000 or 5000, or Redis never gets healthy | macOS AirPlay Receiver holds 5000 and 7000 | Turn it off (see [Machine](#machine)), then `make demo` again |
| `make demo` fails with `address already in use` | Another process on a port from [ports.md](ports.md), often 8080, 8888 or 3000 | The `lsof` line in ports.md names it. Stop it. Never change a port silently |
| `make demo` or a scenario is very slow, containers restart, or the VM runs out of memory | Docker VM memory below about 8 GB, or the kind cluster still running | Give Docker about 8 GB, run `make kind-down`, close heavy apps, then `make demo` |
| `make demo` takes minutes the first time | First build: images are downloaded and compiled | Expected. Boot the day before |
| `demo-dN: the demo is not running` | The demo control plane is not up (for example after `make dev`) | `make demo` |
| A scenario or run shows one odd 503 on `payments`, or a p99 spike, with no fault on | A host or Docker Desktop stall (usually 4–9 ms, sometimes 100–820 ms) pushed a Redis call past its 5 ms budget, so `payments` took its `fail_closed` mode (ADR-0026, ADR-0027, ADR-0034, ADR-0101 §11) | Nothing to fix. It is a laptop limit, not a gateway fault. In the dry run's D2, 1 of 18,000 enterprise answers was such a 503 |
| Playground: `429 … Retry-After` on Fire or a scenario | A run cap: locally one active run at a time across all windows (one client address), at most 3 runs and 700 rps in total, 30 starts an hour per address | Press **Stop** on the other run, or wait the seconds it names |
| Playground entry missing from the navigation | Demo mode is off (`make dev` stack), or the page loaded before `make demo` finished | `make demo`, then reload |
| Login loops or redirects to an odd address | A share is running (logins go through the public URL), or the session expired | `make demo-share-stop`, or log in again |
| `make demo` or `make demo-reset` refuses: `a share is running` | `make demo-share` is active | `make demo-share-stop` first |
| Fault switch stays on, or `getDemo` shows a fault as unknown | An interrupted switch, or toxiproxy lost its proxies | `make demo-fault-clear`; if that fails, `make demo-reset` creates the proxies again |
| D4's shadow report stays empty | Prometheus needs about a minute of shadow decisions | Wait, then switch the window away and back |
| D7's key is not the top row on Throttling | An earlier flood (D2) in the same 15-minute window | Pick the row by the key ID the terminal printed, or `make demo-reset` before D7 |
| Anything else looks wrong | — | `make demo-reset` (about 45 s). If that fails, `make demo-down` then `make demo` |

## Walkthrough video (SC-07)

You record this, about 3 min 30 s, covering D1, D2, D4 and D5. The video is a fallback for live demos and a link for people who will not run the stack. Nothing here records or uploads anything for you.

### Preparation

- `make demo`, then `make demo-reset` right before recording, so D4 starts from the seed.
- Windows as in [Screens to open](#screens-to-open). Use a 1920×1080 screen or a 1280×720 browser window, a terminal font of at least 16 pt and a dark theme for the terminal.
- Recorder: QuickTime Player (File → New Screen Recording) or OBS Studio ([setup.md](setup.md) Step 6). Record each shot separately and cut them together. Speed up waits rather than cutting mid-action.
- Before publishing the video anywhere, scrub every frame: no key value (`spw_…`), no token or JWT (`eyJ…`), no password field with a value, no `.env` file, no developer tools. The login form must not appear. Start each shot after logging in.

### Shot list

| # | Time | Length | Scene | On screen |
| --- | --- | --- | --- | --- |
| 1 | 0:00–0:15 | 15 s | Title | Repository README top (the D2 GIF) or a title card: "Spillway: a distributed rate limiter and API gateway" |
| 2 | 0:15–0:30 | 15 s | The setup | Tab C, Demo dashboard with base load: Replicas 3, Requests per replica, Allowed per tenant |
| 3 | 0:30–1:05 | 35 s | D1 | Terminal, `make demo-d1` (speed up 2× after the first 10 s): free `2xx 10 429 20`, pro `2xx 50 429 0`, the 5 s header lines. End on the `D1:` summary line |
| 4 | 1:05–1:45 | 40 s | D2 | Window A (`test-viewer`), Playground → D2 Noisy neighbour, Results: free-co's chart is almost all *denied (429)*, pro-co's and enterprise-co's all *allowed*. Cut to tab C's *p99 per tenant* for 5 s |
| 5 | 1:45–2:40 | 55 s | D4 | Window B (`test-admin`): New policy `orders-guard` in shadow → publish → Shadow report (speed up the wait) showing `enterprise-co-web` → Promote to enforce → publish → History → Roll back to version N |
| 6 | 2:40–3:15 | 35 s | D5 | Window B, Playground → Faults → Redis cut (D5) → Switch on. Tab C: *Refused otherwise per tenant* (fail_closed), *Limiter mode per policy* (fail_open, fail_closed), *Allowed per tenant* steady. Back to Playground → Switch off |
| 7 | 3:15–3:30 | 15 s | Close | Terminal or README: `make verify-m8` results table, the three-command quick start, the repository URL |

Total: 3 min 30 s. The shots can run 30 s over in total and the video still stays within 4 minutes.

For shot 6 you can also fire visible traffic during the cut: Playground → *Fire traffic* → tenant `pro-co`, route `payments`, 20 requests/s, 10 s. The card shows `503 from gateway-N`. Then route `catalog` shows `200`. In the dry run of this shot, payments had 200 sent and 200 failed, and catalog 200 sent and 200 allowed. Locally only one Playground run can be active at a time.

### Narration

1. **Title.** "This is Spillway, an API gateway with a distributed rate limiter, written in Go, with a control plane and an admin UI. Here are four of its seven demo scenarios, each running live on a laptop."
2. **The setup.** "Three gateway replicas share one Redis Cluster for their counters. Three tenants are on free, pro and enterprise plans, and a simulator sends them normal traffic, all under their limits, so nothing is denied."
3. **D1.** "First, fair limits by plan. The free tenant sends three times its limit of ten a second, and pro sends half of its hundred. Free is held at exactly ten a second. Every refusal is a 429 with standard `RateLimit` headers and `Retry-After`. Pro never sees a 429."
4. **D2.** "Second, a noisy neighbour. From the Playground, which generates traffic server-side so the browser never holds a key, the free tenant floods at fifty times its plan. Only it is throttled. The other two tenants keep every request, and their p99 latency stays flat."
5. **D4.** "Third, a safe rollout. I add a stricter per-consumer limit on orders in shadow mode and publish it. Shadow mode decides but never rejects. The shadow report shows exactly who would be hit: one consumer, enterprise web. I promote it to enforce, and it reaches all three replicas in about a tenth of a second. Then I roll back to the previous version from History. Every step is versioned and audited."
6. **D5.** "Fourth, Redis fails. As an admin, I cut every packet to Redis. Each policy has a declared failure mode: the catalog fails open and keeps serving, payments fails closed with a 503, and orders falls back to a local limit of a third per replica, so the three together still hold the plan. Checks give up within five milliseconds, so latency doesn't suffer. When I switch it off, Redis decides again within seconds."
7. **Close.** "All seven scenarios run from `make demo`, and `make verify-m8` checks each one against the requirement it proves. The design, the decisions and the measurements are in the repository."

Each narration line fits its shot at a calm pace (about 150 words a minute). Record the voice separately if that is easier, and lay it over the cut.

## Regenerating the README GIFs

The README's seven scenario GIFs are scripted, not hand recorded (SC-06, ADR-0099, ADR-0108):

```sh
make demo
make demo-gifs              # all seven, about 13 minutes; or make demo-gifs SCENE=d4
```

vhs (pinned image) records the terminal scenes and Playwright's video records the UI scenes. A scene fails, and its GIF is deleted, if a key, token, JWT or secret appears on screen or in its output. The script resets the demo around the UI scenes and removes every intermediate file. Commit the changed GIFs by hand.
