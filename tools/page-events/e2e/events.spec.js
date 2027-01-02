// What Playwright can do works with pages in Dafny as with any other: run by scripts/page-live.sh. PAGE is the page.
import { expect, test } from "@playwright/test";

const site = "https://page.test";
let friends, wants;

test.beforeEach(async ({ page, context }) => {
  friends = [{ name: "Ana", age: 30 }, { name: "Ben", age: 41 }];
  wants = [];
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.errors = errors;
  await context.grantPermissions(["clipboard-read", "clipboard-write"], { origin: site });
  await page.route(`${site}/**`, route => route.fulfill({ path: process.env.PAGE }));
  await page.route("**/api/friends", async route => {
    if (route.request().method() === "POST") { friends.push(route.request().postDataJSON()); wants.push(route.request().postDataJSON()); return route.fulfill({ status: 201, json: {} }); }
    return route.fulfill({ json: friends });
  });
});
test.afterEach(({ page }) => { expect(page.errors).toEqual([]); });

test("finds things by role, label, text and test id", async ({ page }) => {
  await page.goto(site);
  await expect(page.getByRole("heading", { name: "Friends" })).toBeVisible();
  await expect(page.getByRole("row", { name: "Ana 30" })).toBeVisible();
  await expect(page.getByRole("form", { name: "New friend" }).getByRole("button")).toBeDisabled();
  await expect(page.getByTestId("said")).toHaveText("S 0");
  await expect(page.getByRole("list", { name: "To invite" })).toMatchAriaSnapshot(`
    - list "To invite":
      - listitem:
        - text: Ana
        - button "Remove Ana"
      - listitem:
        - text: Ben
        - button "Remove Ben"
      - listitem:
        - text: Cleo
        - button "Remove Cleo"
  `);
});

test("fills in a form and sends it", async ({ page }) => {
  await page.goto(site);
  const form = page.getByRole("form", { name: "New friend" });
  await form.getByLabel("Name").fill("Zo\u00eb \u{1f600}");
  await form.getByLabel("Note").pressSequentially("hello");
  await form.getByLabel("Birthday").fill("2001-02-03");
  await form.getByLabel("L", { exact: true }).check();
  await expect(form.getByLabel("L", { exact: true })).toBeChecked();
  await expect(form.getByLabel("S", { exact: true })).not.toBeChecked();
  const answered = page.waitForResponse(r => r.request().method() === "POST");
  await form.getByRole("button", { name: "Save" }).click();
  expect((await answered).status()).toBe(201);
  await expect(page.getByTestId("said")).toHaveText("L 2001-02-03 1");
  await expect(form.getByLabel("Name")).toHaveValue("");
  await expect(page.getByRole("row")).toHaveText(["NameAge", "Ana30", "Ben41", "Zo\u00eb \u{1f600}5"]);
  expect(wants).toEqual([{ name: "Zo\u00eb \u{1f600}", age: 5 }]);
});

test("ticks, unticks and chooses", async ({ page }) => {
  await page.goto(site);
  const box = page.locator("#tick"), said = page.locator("#ticked");
  await box.check(); await expect(said).toHaveText("yes");
  await box.uncheck(); await expect(said).toHaveText("no");
  await box.setChecked(true); await expect(said).toHaveText("yes");
  await box.focus(); await page.keyboard.press("Space"); await expect(said).toHaveText("no");
  await page.locator("#choice").selectOption("c"); await expect(page.locator("#chosen")).toHaveText("c");
  await page.locator("#choice").selectOption({ label: "a" }); await expect(page.locator("#choice")).toHaveValue("a");
});

test("writes in every kind of field", async ({ page }) => {
  await page.goto(site);
  await page.locator("#bound").fill("one"); await expect(page.locator("#boundly")).toHaveText("one");
  await page.locator("#bound").clear(); await expect(page.locator("#boundly")).toBeEmpty();
  await page.locator("#loud").pressSequentially("abc"); await expect(page.locator("#loud")).toHaveValue("ABC");
  await page.locator("#lazy").fill("later"); await expect(page.locator("#lazy")).toHaveValue("later");
  await page.locator("#lazy").blur(); await expect(page.locator("#lazily")).toHaveText("later");
  // Events that scripts make, as those of Cypress and Testing Library.
  await page.locator("#bound").evaluate(field => { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(field, "made"); field.dispatchEvent(new Event("input", { bubbles: true })); });
  await expect(page.locator("#boundly")).toHaveText("made");
  await page.locator("#tick").evaluate(box => box.click()); await expect(page.locator("#ticked")).toHaveText("yes");
  await page.locator("#open").dispatchEvent("click"); await expect(page.locator("#draft")).toHaveValue("preset");
});

test("keeps elements that stay in a list", async ({ page }) => {
  await page.goto(site);
  const list = page.getByRole("list", { name: "To invite" }), cleo = await list.getByRole("listitem").filter({ hasText: "Cleo" }).elementHandle();
  await list.getByRole("button", { name: "Remove Ana" }).click();
  await expect(list.getByRole("listitem")).toHaveCount(2);
  expect(await cleo.evaluate(item => item.isConnected && item.previousSibling.textContent)).toBe("BenRemove Ben");
});

test("shows what a server refuses, and tries again", async ({ page }) => {
  let isDown = true;
  await page.route("**/api/friends", route => isDown ? route.fulfill({ status: 503, json: { detail: "closed" } }) : route.fallback());
  await page.goto(site);
  await expect(page.getByRole("alert")).toHaveText("closed");
  isDown = false;
  await page.getByRole("button", { name: "Load again" }).click();
  await expect(page.getByRole("table")).toBeVisible();
  await page.route("**/api/friends", route => route.abort());
  await page.getByRole("button", { name: "Load again" }).click();
  await expect(page.getByRole("alert")).toHaveText("no connection");
});

test("has addresses, and goes back", async ({ page }) => {
  await page.goto(`${site}/start`);
  await page.getByRole("link", { name: "notes" }).click();
  await expect(page).toHaveURL(`${site}/notes?a=1`);
  await expect(page.locator("#path")).toHaveText("/notes?a=1");
  await page.goBack(); await expect(page.locator("#path")).toHaveText("/start");
  await page.goForward(); await expect(page).toHaveURL(/a=1$/);
  await page.reload(); await expect(page.locator("#path")).toHaveText("/notes?a=1");
});

test("remembers", async ({ page }) => {
  await page.addInitScript(() => { if (!localStorage.length) localStorage.setItem("plus:friends/visits", "7"); });
  await page.goto(site);
  await expect(page.getByText("7 visits")).toBeVisible();
  await page.getByRole("button", { name: "Visit" }).click();
  await page.reload();
  await expect(page.getByText("8 visits")).toBeVisible();
});

test("follows a clock that the test moves", async ({ page }) => {
  // Until it is paused, the clock goes on by itself, and on a slow machine it was too late for the next line.
  await page.clock.install({ time: 0 });
  await page.clock.pauseAt(1000);
  await page.goto(site);
  await expect(page.locator("#beats")).toBeEmpty();
  await page.clock.runFor(200);
  await expect(page.locator("#beats")).toHaveText("often");
});

test("calls JavaScript that is part of the page, and hears from it", async ({ page }) => {
  // As in a window of plus-desktop, where a page cannot change this.
  await page.addInitScript(() => Object.defineProperty(window, "dafny", { value: new Proxy({}, { get: () => async () => "the program" }) }));
  await page.goto(site);
  await expect(page.locator("#chart i")).toHaveText(["###", "#", "##"]);
  await page.locator("#chart i").nth(2).click();
  await expect(page.getByTestId("picked")).toHaveText("bar 2");
  const drawn = page.getByTestId("drawn");
  await page.getByRole("button", { name: "Count bars" }).click();
  await expect(drawn).toHaveText("3 bars");
  await page.getByRole("button", { name: "Break" }).click();
  await expect(drawn).toHaveText("out of ink");
  await page.getByRole("button", { name: "Nobody" }).click();
  await expect(drawn).toHaveText("there is no script toString");
});

test("calls the functions of a program around it, and the clipboard", async ({ page }) => {
  await page.exposeFunction("greet", name => `Hello, ${name}!`);
  await page.addInitScript(() => { window.dafny = { greet: name => window.greet(name) }; });
  await page.goto(site);
  await page.getByRole("button", { name: "Greet" }).click();
  await expect(page.getByTestId("greeting")).toHaveText("Hello, Ana!");
  await page.getByRole("button", { name: "Copy" }).click();
  await expect.poll(() => page.evaluate(() => navigator.clipboard.readText())).toBe("copied text");
});
