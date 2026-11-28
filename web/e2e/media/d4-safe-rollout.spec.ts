// docs/media/d4-safe-rollout.gif (SC-06, ADR-0099 §2, ADR-0102 §1):
// test-admin rolls out a stricter per-consumer limit on orders from the
// UI, on the demo's base load: orders-guard (route level, keyed by
// consumer, GCRA 50/s, burst 50) is created in shadow and published; its
// shadow report shows who would be hit (enterprise-co-web's key, the only
// consumer above 50/s); it is promoted to enforce and published; then
// History rolls back to the version before it. make demo-gifs SCENE=d4
// records it (deploy/demo/media.sh, which restores the seed with make
// demo-reset afterwards, also after a failure).
//
// Timeouts (ADR-0061's stall rule, no retries): a publish answers within
// 15 s; the shadow report's counts come from Prometheus, so it is read
// again every 5 s for up to 90 s, as make verify-m6 does (ADR-0061).
import type { Page } from "@playwright/test";

import { login } from "../fixtures";
import { expect, test, type Scene } from "./scene";

const POLICY = "orders-guard";
const PUBLISHED = { timeout: 15_000 };
const REPORT = { timeout: 90_000, intervals: [5_000] };

async function screen(page: Page, name: string) {
  await page.getByRole("navigation", { name: "Screens" }).getByRole("link", { name, exact: true }).click();
}

/** From the working-set link: the diff, a note, Publish; returns the version. */
async function publish(scene: Scene, note: string): Promise<number> {
  const { page } = scene;
  await page.getByRole("link", { name: "review and publish" }).click();
  await expect(page.getByLabel("Diff against the published version")).toBeVisible();
  await scene.watch(1_500);
  await page.getByRole("textbox", { name: "Change note (required)" }).pressSequentially(note, { delay: 20 });
  await page.getByRole("button", { name: /^Publish revision \d+$/ }).click();
  const status = page.getByRole("status").filter({ hasText: /Published version \d+/ });
  await expect(status).toBeVisible(PUBLISHED);
  await scene.check();
  return Number(/Published version (\d+)/.exec((await status.textContent()) ?? "")?.[1]);
}

test("D4 safe rollout: shadow, report, promote, roll back", async ({ scene }) => {
  const { page } = scene;
  await login(page, "test-admin", "/history");
  const newest = page.getByRole("row").nth(1).getByRole("link", { name: /^Version \d+$/ });
  await expect(newest).toBeVisible();
  const base = Number(/(\d+)/.exec((await newest.textContent()) ?? "")?.[1]);
  expect(base, "the published version before the scene").toBeGreaterThan(0);
  await screen(page, "Policies");
  await expect(page.getByRole("heading", { name: "Policies" })).toBeVisible();
  await expect(page.getByRole("link", { name: POLICY, exact: true }), "no orders-guard left from an earlier run (make demo-reset)").toHaveCount(0);
  await scene.start();

  // Shadow: a stricter per-consumer limit on orders.
  await page.getByRole("button", { name: "New policy" }).click();
  await page.getByRole("textbox", { name: "Name" }).pressSequentially(POLICY, { delay: 30 });
  await expect(page.getByRole("combobox", { name: "Level" })).toHaveValue("route");
  await page.getByRole("textbox", { name: "Routes" }).fill("orders");
  await page.getByRole("textbox", { name: "Key template" }).fill("{consumer}");
  await expect(page.getByRole("combobox", { name: "Algorithm" })).toHaveValue("gcra");
  await page.getByRole("combobox", { name: "Failure mode" }).selectOption("fail_open");
  await expect(page.getByRole("combobox", { name: "Mode", exact: true })).toHaveValue("shadow");
  const limit = page.getByRole("group", { name: "Limit 1" });
  await limit.getByRole("textbox", { name: "Rate" }).fill("50");
  await limit.getByRole("textbox", { name: "Period" }).fill("1s");
  await limit.getByRole("textbox", { name: "Burst" }).fill("50");
  await scene.watch(1_500);
  await page.getByRole("button", { name: "Create policy" }).click();
  await expect(page.getByRole("heading", { name: `Policy ${POLICY}` })).toBeVisible();
  const shadow = await publish(scene, `D4: ${POLICY} in shadow`);
  expect(shadow).toBe(base + 1);

  // The shadow report: who would be hit.
  await screen(page, "Policies");
  await page.getByRole("link", { name: POLICY, exact: true }).click();
  await page.getByRole("link", { name: "Shadow report" }).click();
  await expect(page.getByRole("heading", { name: `Shadow report: ${POLICY}` })).toBeVisible();
  const windowSelect = page.getByRole("combobox", { name: "Window" });
  await windowSelect.selectOption("15m");
  const wouldDeny = page.getByLabel("Counts").locator("div").filter({ has: page.getByText("Would deny (shadow)", { exact: true }) }).locator("dd");
  const rows = page.locator("table tbody tr");
  // The report does not refresh by itself: switching the window away and
  // back fetches it again.
  await expect.poll(async () => {
    await scene.check();
    const ok = Number(((await wouldDeny.textContent()) ?? "").replace(/[^\d]/g, "")) > 0 && (await rows.count()) > 0;
    if (!ok) {
      await windowSelect.selectOption("1h");
      await windowSelect.selectOption("15m");
    }
    return ok;
  }, { ...REPORT, message: "the shadow report shows would-denies and a key" }).toBe(true);
  await scene.watch(3_000);

  // Enforce.
  await page.getByRole("button", { name: "Promote to enforce" }).click();
  await expect(page.getByRole("status")).toContainText("Promoted to enforce in the working set.");
  const enforce = await publish(scene, `D4: promote ${POLICY} to enforce`);
  expect(enforce).toBe(shadow + 1);
  await scene.watch(3_000);

  // Roll back from History.
  await screen(page, "History");
  await page.getByRole("link", { name: `Version ${base}`, exact: true }).click();
  await expect(page.getByRole("heading", { name: `Version ${base}` })).toBeVisible();
  await page.getByRole("button", { name: `Roll back to version ${base}` }).click();
  const dialog = page.getByRole("dialog", { name: `Roll back to version ${base}?` });
  await expect(dialog.getByRole("list", { name: "Changes" })).toContainText(`removed policy ${POLICY}`);
  await scene.watch(1_500);
  await dialog.getByRole("textbox", { name: "Change note (required)" }).pressSequentially(`D4: roll back to version ${base}`, { delay: 20 });
  await dialog.getByRole("button", { name: `Roll back to version ${base}` }).click();
  await expect(dialog).toBeHidden(PUBLISHED);
  await expect(page.getByRole("status").filter({ hasText: "Published version" })).toContainText(`a copy of version ${base}`);
  await scene.watch(2_000);
  await screen(page, "Policies");
  await expect(page.getByRole("link", { name: POLICY, exact: true })).toHaveCount(0);
  await scene.watch(2_000);
});
