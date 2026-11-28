// make demo-gifs' UI scenes (SC-06, ADR-0099 §1, §3): the specs in
// e2e/media/ against make demo, one per GIF, each in the project "media"
// with a 1280×720 viewport and video of the same size (D2's spec uses
// 1440×810 so its three tenant cards fit side by side); deploy/demo/media.sh
// scales each video to the GIF's 960 px. playwright.config.ts's
// browser, timeouts and no retries, without its global setup and teardown
// (they would replace the demo's working set with the e2e fixture). Never
// part of make test-e2e or CI: the specs need the demo stack and
// deploy/demo/media.sh's environment.
import { defineConfig, devices } from "@playwright/test";

import base from "./playwright.config";

const size = { width: 1280, height: 720 };

export default defineConfig({
  ...base,
  testDir: "e2e/media",
  testMatch: "*.spec.ts",
  testIgnore: [],
  globalSetup: undefined,
  globalTeardown: undefined,
  reporter: [["list"]],
  // A scene lasts up to a scenario's minute plus its waits.
  timeout: 240_000,
  projects: [{ name: "media", use: { ...devices["Desktop Chrome"], viewport: size, video: { mode: "on", size } } }],
});
