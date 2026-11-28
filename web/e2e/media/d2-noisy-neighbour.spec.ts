// docs/media/d2-noisy-neighbour.gif (SC-06, ADR-0099 §2): test-viewer runs
// the Playground's D2 scenario on the demo: free-co floods orders at 50×
// its plan and is mostly denied, while pro-co and enterprise-co stay
// allowed with flat p99. make demo-gifs SCENE=d2 records it
// (deploy/demo/media.sh). The Playground never receives a key (UI-07).
//
// Timeouts (ADR-0061's stall rule, no retries): a run's first results
// arrive once its keys are applied on every gateway (at most 10 s), so the
// cards get 30 s; the scene then shows 30 s of the 60 s run (the whole run
// with its closing p99 lines would not fit a 2 MB GIF).
import { login } from "../fixtures";
import { expect, test } from "./scene";

// Three cards of 22rem side by side next to the navigation.
const size = { width: 1440, height: 810 };
test.use({ viewport: size, video: { mode: "on", size } });

test("D2 noisy neighbour: the Playground's D2 scenario", async ({ scene }) => {
  const { page } = scene;
  await login(page, "test-viewer", "/playground");
  await expect(page.getByRole("heading", { name: "Playground" })).toBeVisible();
  await scene.start();

  await page.getByRole("button", { name: "D2 Noisy neighbour" }).click();
  for (const tenant of ["free-co", "pro-co", "enterprise-co"]) {
    await expect(page.getByRole("article", { name: tenant })).toBeVisible({ timeout: 30_000 });
  }
  // The results are below the forms: bring them into view, smoothly.
  await page.getByRole("region", { name: "Results" }).evaluate((e) => e.scrollIntoView({ behavior: "smooth", block: "start" }));
  await scene.check();
  await scene.watch(30_000);
  await scene.end();
  // Not in the GIF: stop the run, so the next scene meets no Playground load.
  await page.getByRole("button", { name: "Stop" }).click();
  await expect(page.getByText(/^Ended \(/)).toBeVisible({ timeout: 15_000 });
});
