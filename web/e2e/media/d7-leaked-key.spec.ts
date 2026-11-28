// docs/media/d7-leaked-key.gif (SC-06, ADR-0099 §2): while make demo-d7
// floods orders with a fresh free-co-partner key, test-admin finds the key
// at the top of Throttling's heavy hitters and blocks it with a note (one
// click: a deny access-list entry on the key, an identity change, CP-20).
// deploy/demo/media.sh starts the scenario and passes the key's ID in
// MEDIA_D7_KEY_ID once heavy hitters show it; the screen shows the key's
// ID and digest only, never the key.
//
// Timeouts (ADR-0061's stall rule, no retries): Throttling refreshes every
// 5 s, so the key's row gets 30 s; the block's answer 15 s.
import { login } from "../fixtures";
import { expect, test } from "./scene";

const keyID = process.env.MEDIA_D7_KEY_ID ?? "";

test("D7 leaked key: block it from Throttling's heavy hitters", async ({ scene }) => {
  expect(keyID, "MEDIA_D7_KEY_ID (set by deploy/demo/media.sh)").toMatch(/^\d+$/);
  const { page } = scene;
  await login(page, "test-admin", "/throttling");
  await expect(page.getByRole("heading", { name: "Throttling" })).toBeVisible();
  await scene.start();

  const keys = page.locator(".card").filter({ has: page.getByRole("heading", { name: "Top throttled keys" }) });
  // The columns: digest (row header), policy, consumer, API key, denied, …
  const row = keys.locator("tbody tr").filter({ has: page.locator("td:nth-of-type(3)", { hasText: new RegExp(`^${keyID}$`) }) });
  await expect(row).toBeVisible({ timeout: 30_000 });
  await expect(keys.locator("tbody tr").first()).toContainText(keyID);
  await scene.watch(2_000);

  await row.getByRole("button", { name: /^Actions for / }).click();
  const actions = page.getByRole("complementary", { name: "Selected key" });
  await expect(actions.locator("dd").nth(2)).toHaveText(keyID);
  await scene.watch(1_500);
  await actions.getByRole("button", { name: "Block key" }).click();
  const dialog = page.getByRole("dialog", { name: `Block API key ${keyID}` });
  await dialog.getByLabel("Note (optional)").pressSequentially("D7: leaked key flooding orders", { delay: 30 });
  await scene.check();
  await dialog.getByRole("button", { name: "Block key" }).click();
  await expect(dialog.getByRole("status")).toContainText(`denies API key ${keyID}`, { timeout: 15_000 });
  await scene.watch(3_000);
  await dialog.getByRole("button", { name: "Close" }).click();
  await scene.watch(8_000);
});
