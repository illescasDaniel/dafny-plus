// The page in a real browser, with Playwright. tests/PageTests.dfy does the same without one, which is faster; here the browser itself is tried too.
import { expect, test } from "@playwright/test";

test.beforeEach(async ({ page }) => {
  // The page is one file, so no server has to run. Answer the requests of your page here as well: route.fulfill({ json: ... }).
  await page.route("https://page.test/**", route => route.fulfill({ path: "../bin/index.html" }));
  await page.goto("https://page.test/");
});

test("adds something, does it, and clears it", async ({ page }) => {
  const field = page.getByLabel("What is to do?"), add = page.getByRole("button", { name: "Add" });
  await expect(add).toBeDisabled();
  await field.fill("Water the plants");
  await add.click();
  await field.fill("Call Ana");
  await field.press("Enter");
  await expect(field).toHaveValue("");
  await expect(page.getByRole("listitem")).toHaveText(["Water the plants", "Call Ana"]);

  await page.getByLabel("Call Ana").check();
  await expect(page.getByText("1 of 2 left")).toBeVisible();
  await page.getByRole("button", { name: "Clear what is done" }).click();
  await expect(page.getByRole("listitem")).toHaveText(["Water the plants"]);
});

test("remembers what there is to do", async ({ page }) => {
  await page.getByLabel("What is to do?").fill("Call Ana");
  await page.keyboard.press("Enter");
  await expect(page.getByRole("listitem")).toHaveCount(1);
  await page.reload();
  await expect(page.getByLabel("Call Ana")).not.toBeChecked();
});
