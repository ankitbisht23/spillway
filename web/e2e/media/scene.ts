// The README's UI recordings (SC-06, ADR-0099 §3, §4): the fixture "scene"
// opens the page that Playwright records (playwright.media.config.ts),
// lets the spec log in, and from the spec's start() on checks at every step
// that no API key, JWT, the dev password or a client secret is rendered in
// the page's text or any input's value. Any console message or page error
// fails the spec, and so does an API key in any response body but Keycloak's
// token endpoint (which hands the page its tokens by design; they are never
// rendered). After the spec it saves the video as
// test-results/media/<scene>.webm and the scene's start and end, in seconds
// since the video's first frame, as test-results/media/<scene>.scene, which
// deploy/demo/media.sh cuts and converts into docs/media/<scene>.gif: the
// login form is never in a GIF. A failure message never prints a key, a
// token or the password.
import { mkdirSync, writeFileSync } from "node:fs";
import { basename, join } from "node:path";

import { test as base, expect, type Page } from "@playwright/test";

import { TOKEN_ENDPOINT } from "../env";

const API_KEY = /spw_[0-9A-Za-z]{8}_[0-9A-Za-z]{43}/;

/** ADR-0099 §4: what must never be on screen. */
export const FORBIDDEN: readonly (readonly [string, RegExp])[] = [
  ["an API key", API_KEY],
  ["a JWT", /eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\./],
  ["the dev password", /dev-only-not-secret/],
  ["a client secret", /client_secret/],
];

/** s with everything FORBIDDEN replaced, for failure messages. */
export function redact(s: string): string {
  return FORBIDDEN.reduce((acc, [, re]) => acc.replace(new RegExp(re.source, "g"), "<redacted>"), s);
}

/** Which FORBIDDEN things text holds, by name. */
export function forbiddenIn(text: string): string[] {
  return FORBIDDEN.filter(([, re]) => re.test(text)).map(([what]) => what);
}

export interface Scene {
  /** The recorded page. */
  page: Page;
  /** Marks the GIF's first frame (after the login) and checks the screen. */
  start(): Promise<void>;
  /** Checks the page's text and every input's value. */
  check(): Promise<void>;
  /** Waits ms, checking the screen every second. */
  watch(ms: number): Promise<void>;
  /** Marks the GIF's last frame, for a spec that tidies up after it (default: the spec's end). */
  end(): Promise<void>;
}

export const test = base.extend<{ scene: Scene }>({
  scene: [async ({ context }, use, testInfo) => {
    const name = basename(testInfo.file, ".spec.ts");
    // At or before the video's first frame: the cut can only fall later
    // than the real start, never on the login form.
    const t0 = Date.now();
    const page = await context.newPage();
    const messages: string[] = [];
    const leaks: string[] = [];
    const reading: Promise<void>[] = [];
    page.on("console", (m) => void messages.push(redact(`${m.type()}: ${m.text()}`)));
    page.on("pageerror", (e) => void messages.push(redact(`page error: ${e.message}`)));
    page.on("response", (r) => {
      const url = r.url();
      // The streams' bodies never end while the page is open.
      if (url === TOKEN_ENDPOINT || (r.headers()["content-type"] ?? "").startsWith("text/event-stream")) return;
      reading.push(r.text().then((body) => {
        if (API_KEY.test(body)) leaks.push(`an API key in the response to ${r.request().method()} ${new URL(url).pathname}`);
      }, () => {}));
    });

    let startS: number | null = null;
    let endS: number | null = null;
    const check = async () => {
      const shown = await page.evaluate(() => [
        document.body.innerText,
        ...Array.from(document.querySelectorAll("input, textarea, select"), (e) => (e as HTMLInputElement).value),
      ].join("\n"));
      expect(forbiddenIn(shown), "on screen").toEqual([]);
    };
    await use({
      page,
      async start() {
        await check();
        startS = (Date.now() - t0) / 1000;
      },
      check,
      async watch(ms) {
        for (const end = Date.now() + ms; Date.now() < end;) {
          await page.waitForTimeout(Math.min(1000, end - Date.now()));
          await check();
        }
      },
      async end() {
        await check();
        endS = (Date.now() - t0) / 1000;
      },
    });
    endS ??= (Date.now() - t0) / 1000;
    await page.close();
    await Promise.all(reading);
    expect(messages, "console messages and page errors").toEqual([]);
    expect(leaks, "API keys in responses").toEqual([]);
    expect(startS, "the spec marked the scene's start").not.toBeNull();
    const dir = join(testInfo.project.outputDir, "media");
    mkdirSync(dir, { recursive: true });
    await page.video()?.saveAs(join(dir, `${name}.webm`));
    writeFileSync(join(dir, `${name}.scene`), `${(startS ?? 0).toFixed(3)} ${(endS ?? 0).toFixed(3)}\n`);
  }, { scope: "test" }],
});

export { expect };
