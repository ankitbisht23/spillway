package deploy

import (
	"io/fs"
	"regexp"
	"slices"
	"strings"
	"testing"
)

// composeInternal are the compose variables .env.example leaves out on
// purpose, each set by the script named.
var composeInternal = map[string]string{
	"DEMO_ISSUER":                    "deploy/demo/share.sh (share.env)",
	"DEMO_KC_HOSTNAME":               "deploy/demo/share.sh (share.env)",
	"DEMO_SHARE_UID":                 "deploy/demo/share.sh",
	"DEMO_SHARE_GID":                 "deploy/demo/share.sh",
	"DEMO_TUNNEL_COMMAND":            "deploy/demo/share.sh",
	"SPILLWAY_GATEWAY_CONFIG":        "the managed-gateway tests and verify-m5/m6",
	"SPILLWAY_GATEWAY_IDENTITY":      "the managed-gateway tests and verify-m5/m6",
	"SPILLWAY_GATEWAY_CONTROL_PLANE": "the managed-gateway tests and verify-m5/m6",
}

// TestEnvExampleCoversCompose: every ${VAR} a compose file interpolates is
// in .env.example, set or commented out, or on composeInternal (the M0
// box: .env.example with every variable).
func TestEnvExampleCoversCompose(t *testing.T) {
	env, err := fs.ReadFile(repo, ".env.example")
	if err != nil {
		t.Fatal(err)
	}
	listed := map[string]bool{}
	for line := range strings.SplitSeq(string(env), "\n") {
		name, _, ok := strings.Cut(strings.TrimLeft(line, "# "), "=")
		if ok {
			listed[name] = true
		}
	}
	files, err := fs.Glob(repo, "deploy/compose/*.yml")
	if err != nil {
		t.Fatal(err)
	}
	files = append(files, composeFiles...)
	slices.Sort(files)
	files = slices.Compact(files)
	ref := regexp.MustCompile(`\$\{([A-Z_][A-Z0-9_]*)`)
	for _, f := range files {
		b, err := fs.ReadFile(repo, f)
		if err != nil {
			t.Fatal(err)
		}
		for line := range strings.SplitSeq(string(b), "\n") {
			if strings.HasPrefix(strings.TrimSpace(line), "#") {
				continue
			}
			for _, m := range ref.FindAllStringSubmatch(line, -1) {
				if v := m[1]; !listed[v] && composeInternal[v] == "" {
					t.Errorf("%s: ${%s} is not in .env.example (nor on composeInternal)", f, v)
				}
			}
		}
	}
}
