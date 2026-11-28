#!/usr/bin/env bash
# make demo-gifs [SCENE=d1|…|d7] (SC-06, ADR-0099 §3–§5, ADR-0108): records the
# README's scenario GIFs, docs/media/d1-fair-limits.gif …
# d7-leaked-key.gif, against the running demo (make demo).
#
#   media.sh            every scene, D1 to D7
#   media.sh d4         one scene
#
# Terminal scenes (D1, D3, D5, D6): vhs (the pinned image below) runs the
# tape docs/media/tapes/<scene>.tape in the compose network with a static
# demo-traffic built for the Docker host's architecture (bin/media/) and
# the SPILLWAY_DEMO_* settings passed by name; the container gets no Docker
# socket. D3, D5 and D6 run their scenario, so the base-load service is
# stopped first and started again after, as make demo-dN does.
#
# UI scenes (D2, D4, D7): Playwright 1.64.1 (the repository's pin) records
# web/e2e/media/<scene>.spec.ts with playwright.media.config.ts; the spec
# marks the scene's start after the login, and ffmpeg (from the vhs image)
# cuts the video there, speeds it up to fit 20 s and converts it to a
# 960 px GIF (two passes, mpdecimate: ADR-0108 §6).
# For D7 the script starts make demo-d7's scenario first and passes the
# leaked key's ID once heavy hitters show it.
#
# Leak checks fail a scene and delete its GIF (ADR-0099 §4): a terminal
# scene's screen capture (.ascii) and its whole output must not match an
# API key, a JWT, the dev password, client_secret or the service client's
# secret; a UI spec checks the screen at every step, every response body
# and the console itself. Each GIF must be at most 2 MB and 20 s: over
# 2 MB (2,000,000 bytes) it is converted again at 64 colours, then at
# 64 colours and 10 fps, then at 32 colours and 10 fps, and the scene
# fails if it is still over. Every GIF's size is printed.
#
# Before each UI scene and after the last one the demo is reset to its
# seed (make demo-reset), so a scene never meets an earlier scene's
# policy, key, block or heavy hitter. On every exit the script starts the base load
# again if it stopped it, switches the demo's faults off after a failure,
# and removes docs/media/.work/, bin/media/, web/test-results/ and
# web/playwright-report/. Nothing here prints a key, a token or a secret.
set -euo pipefail
cd "$(dirname "$0")/../.."

VHS_IMAGE=ghcr.io/charmbracelet/vhs:v0.12.1@sha256:ea49a6a1c529be83153e88321892b5585964418f0b9055e8c1e0d732194234a3
MAX_BYTES=2000000 # 2 MB
MAX_SECONDS=20
work=docs/media/.work
results=web/test-results/media

compose=(docker compose --env-file .env.example)
if [ -f .env.local ]; then compose+=(--env-file .env.local); fi
demo=("${compose[@]}" -f compose.yaml -f deploy/compose/demo.compose.yml --profile replicas --profile demo)

# The demo-traffic settings, as the demo-traffic service has them
# (deploy/compose/demo.compose.yml); the secret is the dev value unless the
# environment sets SPILLWAY_CI_CLIENT_SECRET. Passed to the container by
# name only, never on a command line.
export SPILLWAY_DEMO_CP_URL=http://controlplane:8080
export SPILLWAY_DEMO_TOKEN_URL=http://keycloak:8080/auth/realms/spillway/protocol/openid-connect/token
export SPILLWAY_DEMO_CLIENT_ID=spillway-ci
export SPILLWAY_DEMO_CLIENT_SECRET="${SPILLWAY_CI_CLIENT_SECRET:-dev-only-not-secret}"
export SPILLWAY_DEMO_GATEWAYS=http://gateway-1:8000,http://gateway-2:8000,http://gateway-3:8000
export SPILLWAY_DEMO_ADMIN_URLS=http://gateway-1:8001,http://gateway-2:8001,http://gateway-3:8001

# name prints a scene's file name; kind prints "terminal" or "ui".
name() {
	case "$1" in
	d1) echo d1-fair-limits ;;
	d2) echo d2-noisy-neighbour ;;
	d3) echo d3-distributed-accuracy ;;
	d4) echo d4-safe-rollout ;;
	d5) echo d5-redis-failure ;;
	d6) echo d6-upstream-protection ;;
	d7) echo d7-leaked-key ;;
	esac
}
kind() {
	case "$1" in
	d2 | d4 | d7) echo ui ;;
	*) echo terminal ;;
	esac
}

case "${1:-}" in
"") scenes=(d1 d2 d3 d4 d5 d6 d7) ;;
d[1-7]) scenes=("$1") ;;
*)
	echo "usage: $0 [d1|…|d7] (make demo-gifs, make demo-gifs SCENE=d4)" >&2
	exit 2
	;;
esac

# The demo must run: the control plane is the demo's, and GET /api/v1/demo
# exists (401 without a token; with demo mode off it answers 404 before
# authentication, SC-08).
id=$("${compose[@]}" ps -q --status running controlplane)
if [ -z "$id" ] || [ "$(docker inspect -f '{{index .Config.Labels "spillway.demo"}}' "$id")" != "true" ] ||
	[ "$(curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/api/v1/demo)" != 401 ]; then
	echo "demo-gifs: the demo is not running; start it with make demo" >&2
	exit 1
fi
if [ -f deploy/demo/run/share.env ]; then
	echo "demo-gifs: make demo-share is running; stop it first (make demo-share-stop)" >&2
	exit 1
fi

base_stopped=0
d7_pid=""
reset_needed=0
cleanup() {
	local rc=$?
	if [ -n "$d7_pid" ] && kill -0 "$d7_pid" 2>/dev/null; then
		kill -INT "$d7_pid" 2>/dev/null || true
		wait "$d7_pid" 2>/dev/null || true
	fi
	if [ "$base_stopped" = 1 ]; then base_start; fi
	if [ "$rc" != 0 ]; then deploy/demo/demo.sh fault clear >/dev/null 2>&1 || true; fi
	if [ "$reset_needed" = 1 ]; then
		echo "demo-gifs: make demo-reset (the UI scenes changed the demo's config, keys or blocks)"
		deploy/demo/demo.sh reset >/dev/null 2>&1 || echo "demo-gifs: make demo-reset failed; run it by hand" >&2
	fi
	rm -rf "$work" bin/media web/test-results web/playwright-report
	exit "$rc"
}
trap cleanup EXIT

base_stop() {
	"${demo[@]}" stop demo-traffic >/dev/null 2>&1
	base_stopped=1
}
base_start() {
	if ! "${demo[@]}" up -d --no-deps --wait --wait-timeout 120 demo-traffic >/dev/null 2>&1; then
		echo "demo-gifs: the base load did not start again; make demo starts it" >&2
	fi
	base_stopped=0
}

# ffmpeg and ffprobe from the vhs image, with the repository mounted at
# /repo (working directory).
ff() {
	local tool=$1
	shift
	docker run --rm -v "$PWD:/repo" -w /repo --entrypoint "$tool" "$VHS_IMAGE" -v error "$@"
}

# leaks fails when a text file holds a key, a JWT, the dev password,
# client_secret or the service client's secret; it prints only what kind.
leaks() {
	local f=$1 found=""
	grep -Eq 'spw_[0-9A-Za-z]{8}_[0-9A-Za-z]{43}' "$f" && found+=" an API key"
	grep -Eq 'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.' "$f" && found+=" a JWT"
	grep -Fq 'dev-only-not-secret' "$f" && found+=" the dev password"
	grep -Fq 'client_secret' "$f" && found+=" client_secret"
	grep -Fq -- "$SPILLWAY_DEMO_CLIENT_SECRET" "$f" && found+=" the client secret"
	if [ -n "$found" ]; then
		echo "demo-gifs: FAIL: $(basename "$f") holds$found" >&2
		return 1
	fi
}

# gif converts input (a video or a GIF) from start s at speed× into out:
# fps frames a second, colours colours (palette from the cut itself, a
# first pass), at most 20 s, with filters (for videos: mpdecimate, which
# keeps a frame only when the page changed, so the video's encoding noise
# does not turn every frame into a new GIF frame, and the scale to 960 px)
# after the speed-up. Frames keep their own durations (variable rate).
gif() {
	local in=$1 out=$2 start=$3 speed=$4 colours=$5 fps=$6 filters=$7 f
	f="setpts=PTS/$speed,fps=$fps${filters:+,$filters}"
	ff ffmpeg -y -ss "$start" -i "$in" -vf "$f,palettegen=max_colors=$colours" -t "$MAX_SECONDS" -update 1 "$out.png"
	ff ffmpeg -y -ss "$start" -i "$in" -i "$out.png" -lavfi "[0:v]$f[x];[x][1:v]paletteuse=dither=bayer" \
		-t "$MAX_SECONDS" -fps_mode vfr -loop 0 "$out"
	rm -f "$out.png"
}

bytes() { wc -c <"$1" | tr -d ' '; }
seconds() { ff ffprobe -show_entries format=duration -of csv=p=0 "$1"; }

# finish checks a GIF's size and length, converts it again when it is over
# 2 MB (64 colours, then 64 colours and 10 fps, then 32 colours and 10 fps:
# a scrolling terminal changes the whole screen with every line, so its
# size follows the colours, not the frame rate; ADR-0108 §7) from src (the
# GIF itself or the video), and moves it to docs/media/.
finish() {
	local n=$1 gif_in=$2 src=$3 start=$4 speed=$5 scale=$6 size len
	size=$(bytes "$gif_in")
	if [ "$size" -gt "$MAX_BYTES" ]; then
		echo "demo-gifs: $n.gif is $size bytes; again at 64 colours"
		gif "$src" "$work/$n.64.gif" "$start" "$speed" 64 12 "$scale"
		gif_in="$work/$n.64.gif"
		size=$(bytes "$gif_in")
	fi
	if [ "$size" -gt "$MAX_BYTES" ]; then
		echo "demo-gifs: $n.gif is $size bytes; again at 64 colours and 10 fps"
		gif "$src" "$work/$n.10.gif" "$start" "$speed" 64 10 "$scale"
		gif_in="$work/$n.10.gif"
		size=$(bytes "$gif_in")
	fi
	if [ "$size" -gt "$MAX_BYTES" ]; then
		echo "demo-gifs: $n.gif is $size bytes; again at 32 colours and 10 fps"
		gif "$src" "$work/$n.32.gif" "$start" "$speed" 32 10 "$scale"
		gif_in="$work/$n.32.gif"
		size=$(bytes "$gif_in")
	fi
	if [ "$size" -gt "$MAX_BYTES" ]; then
		echo "demo-gifs: FAIL: $n.gif is still $size bytes (at most $MAX_BYTES)" >&2
		return 1
	fi
	len=$(seconds "$gif_in")
	if awk -v l="$len" -v m="$MAX_SECONDS" 'BEGIN { exit !(l > m + 0.5) }'; then
		echo "demo-gifs: FAIL: $n.gif lasts $len s (at most $MAX_SECONDS s; raise the tape's PlaybackSpeed)" >&2
		return 1
	fi
	mv "$gif_in" "docs/media/$n.gif"
	printf 'demo-gifs: docs/media/%s.gif %d bytes (%.1f MB), %.1f s\n' "$n" "$size" "$(awk -v b="$size" 'BEGIN { print b / 1000000 }')" "$len"
}

terminal() {
	local scene=$1 n
	n=$(name "$scene")
	if [ ! -x bin/media/demo-traffic ]; then
		arch=$(docker info --format '{{.Architecture}}')
		case "$arch" in
		aarch64 | arm64) arch=arm64 ;;
		x86_64 | amd64) arch=amd64 ;;
		*)
			echo "demo-gifs: unsupported Docker architecture $arch" >&2
			return 1
			;;
		esac
		CGO_ENABLED=0 GOOS=linux GOARCH=$arch go build -trimpath -o bin/media/demo-traffic ./cmd/demo-traffic
	fi
	if [ "$scene" != d1 ]; then base_stop; fi
	echo "demo-gifs: $scene: vhs docs/media/tapes/$n.tape"
	docker run --rm --network spillway_default \
		-v "$PWD/docs/media/tapes:/tapes:ro" -v "$PWD/$work:/vhs" \
		-v "$PWD/bin/media/demo-traffic:/usr/local/bin/demo-traffic:ro" \
		-e SPILLWAY_DEMO_CP_URL -e SPILLWAY_DEMO_TOKEN_URL -e SPILLWAY_DEMO_CLIENT_ID \
		-e SPILLWAY_DEMO_CLIENT_SECRET -e SPILLWAY_DEMO_GATEWAYS -e SPILLWAY_DEMO_ADMIN_URLS \
		"$VHS_IMAGE" "/tapes/$n.tape" >"$work/$n.vhs.log" 2>&1 || {
		echo "demo-gifs: FAIL: vhs failed for $n (its log: $work/$n.vhs.log, removed on exit)" >&2
		tail -n 5 "$work/$n.vhs.log" | cut -c1-200 >&2
		return 1
	}
	if [ "$base_stopped" = 1 ]; then base_start; fi
	leaks "$work/$n.ascii" && leaks "$work/$n.log" || {
		rm -f "$work/$n.gif"
		return 1
	}
	finish "$n" "$work/$n.gif" "$work/$n.gif" 0 1 ""
}

ui() {
	local scene=$1 n start end speed
	n=$(name "$scene")
	# Each UI scene starts from the seed: no policy, key or block of an
	# earlier scene, and no heavy hitter of D2's Playground flood above D7's
	# key (heavy-hitter windows live in the demo database).
	echo "demo-gifs: $scene: make demo-reset first"
	reset_needed=1
	deploy/demo/demo.sh reset >"$work/reset.log" 2>&1 || {
		echo "demo-gifs: FAIL: make demo-reset failed" >&2
		return 1
	}
	rm -rf "$results"
	local vars=()
	if [ "$scene" = d7 ]; then
		echo "demo-gifs: d7: make demo-d7's scenario in the background"
		BLOCK="" deploy/demo/scenario.sh d7 >"$work/d7.log" 2>&1 &
		d7_pid=$!
		local key="" i
		for i in $(seq 1 60); do
			key=$(sed -nE 's/.*heavy hitters: key #([0-9]+) of free-co-partner is #.*/\1/p' "$work/d7.log" | head -n 1)
			[ -n "$key" ] && break
			sleep 1
		done
		if [ -z "$key" ]; then
			echo "demo-gifs: FAIL: d7: heavy hitters did not show the leaked key within 60 s" >&2
			return 1
		fi
		vars=(MEDIA_D7_KEY_ID="$key")
	fi
	echo "demo-gifs: $scene: Playwright web/e2e/media/$n.spec.ts"
	env ${vars[@]+"${vars[@]}"} pnpm -C web exec playwright test -c playwright.media.config.ts "e2e/media/$n.spec.ts"
	if [ -n "$d7_pid" ]; then
		wait "$d7_pid" || echo "demo-gifs: d7's scenario exited non-zero (its output: $work/d7.log)" >&2
		d7_pid=""
		leaks "$work/d7.log"
	fi
	read -r start end <"$results/$n.scene"
	speed=$(awk -v s="$start" -v e="$end" -v m="$MAX_SECONDS" 'BEGIN { v = (e - s) / (m - 0.5); if (v < 1) v = 1; printf "%.3f", v }')
	echo "demo-gifs: $n: scene $start s – $end s of the video, at ${speed}×"
	gif "$results/$n.webm" "$work/$n.gif" "$start" "$speed" 128 12 "mpdecimate,scale=960:-1:flags=lanczos"
	finish "$n" "$work/$n.gif" "$results/$n.webm" "$start" "$speed" "mpdecimate,scale=960:-1:flags=lanczos"
}

mkdir -p "$work" bin/media
for scene in "${scenes[@]}"; do
	"$(kind "$scene")" "$scene"
done
total=0
for scene in "${scenes[@]}"; do
	total=$((total + $(bytes "docs/media/$(name "$scene").gif")))
done
printf 'demo-gifs: %d GIF(s), %d bytes (%.1f MB) in all\n' "${#scenes[@]}" "$total" "$(awk -v b="$total" 'BEGIN { print b / 1000000 }')"
