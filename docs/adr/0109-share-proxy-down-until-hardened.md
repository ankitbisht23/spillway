# 0109. Public demo share: the proxy stays down until the realm is hardened

- **Status:** Accepted
- **Date:** 2026-11-28
- **Requirement IDs:** SC-09, SEC-05

## Context

ADR-0097 §3 orders `make demo-share` as: start the tunnel (step 3), write `share.env` and recreate Keycloak, the control plane, the gateways and the demo Grafana (step 4), then harden the realm with `demo-traffic share-config` (step 5): rotate the `spillway-ci` and `gateway-tests` secrets, disable `rbac-tests` and the test users except `test-viewer`, set `test-admin`'s password and turn on brute-force detection. Caddy already runs when the share starts (the demo needs it), so from step 3 on the tunnel reaches `caddy:8888`, and through it Keycloak and the control plane, while the realm still has the dev values that are public in the repository (`realm.json`). The window lasts about 60–90 s (two Keycloak recreates). In it, a `client_credentials` grant for `spillway-ci` with `dev-only-not-secret` through the public URL returns an admin token. The control plane accepts it, and it stays valid for the realm's 300 s token lifespan after the rotation, because nothing revokes it. With a quick tunnel the URL is random and appears only in the script's output. With `TUNNEL=named` the hostname is fixed and known in advance (setup.md Step 7). ADR-0097's own "Alternatives considered" names this exact threat: "anyone could mint an admin service token with the repository's `dev-only-not-secret`". So the step order contradicted the ADR's own intent. The M1–M8 review found this (P1, security lens).

## Decision

1. **Caddy is stopped before the tunnel starts and started after share-config succeeds.** `deploy/demo/share.sh start` runs `docker compose … stop caddy` just after it arms its failure trap and before step 3. It runs `up -d --wait --no-deps caddy` right after step 5, before the simulator restart (step 6) and before it prints `shared at`. In between, cloudflared (or the stand-in) has no origin to reach, so the public URL answers 502 and no request reaches Keycloak, the control plane or Grafana. This applies to every tunnel kind. Caddy's configuration does not depend on the share's settings, so starting it does not recreate it, and it keeps its fixed address (172.29.255.10), which `SPILLWAY_CP_TRUSTED_PROXIES` relies on.
2. **`make demo-share-stop` starts Caddy too** (`up -d --wait --no-deps caddy`, after its recreates). A share that failed while Caddy was stopped therefore leaves the demo whole on `localhost:8888`. When Caddy already runs, this does nothing.
3. **New check s14** (`demo-traffic share-check --only s14`, run inside `tunnel-stand-in` with `docker compose exec` by `TUNNEL=stand-in`, just before share-config). From the tunnel's own address, a `spillway-ci` grant with the dev secret through `http://caddy:8888/auth` gets no answer, and neither does `GET http://caddy:8888/api/ui-config`. PASS only when both get no answer. With the old order both answered 200, a token included. `make verify-m8`'s step S expects s1–s14 (`test/verify/m8.sh`). The check prints statuses and booleans only, never a token, and a unit test (`TestShareCheckS14`) shows that.
4. Real tunnels stay the user's: nothing here starts one. setup.md Step 6 and docs/demo.md say that the link answers 502 until the script prints `shared at`.

This amends ADR-0097 §3's step order and its §4 check table (s14 added). The other parts of ADR-0097 and ADR-0105 are unchanged.

## Consequences

- No public request reaches the stack until the dev credentials are gone, for quick and named tunnels alike. A token minted with a dev secret through the tunnel is no longer possible.
- During the first minute or two of a share, visitors who already have the URL see 502, and so does `localhost:8888`. Localhost logins already fail during a share.
- `make demo-share-test` gains one check and a few seconds for Caddy's restart.

## Alternatives considered

- **Starting a named tunnel last** (its URL is known up front). This covers only `TUNNEL=named`. A quick tunnel must run before the URL exists, so the quick-tunnel window would stay open.
- **Hardening the realm before the tunnel starts.** share-config needs the URL for `admin-ui`'s redirect URIs and web origins, and Keycloak must be recreated with the URL's `KC_HOSTNAME` first, because a recreate re-imports the dev realm. A named tunnel's URL is known up front, so this order would work for it. A quick tunnel's URL exists only once the tunnel runs, so the two kinds would need different orders. Stopping the proxy gives one order for both.
- **Revoking tokens after the rotation** (Keycloak's not-before push). This shortens the token lifetime but leaves the window in which a token can be minted and used.
