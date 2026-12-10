// Optional: install Playwright outside this repository and provide it via NODE_PATH.
const { chromium } = require("playwright");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const base = process.env.MIZAN_BASE_URL || "http://localhost:5100";
const screenshots = process.env.MIZAN_SCREENSHOTS || "/tmp/mizan-screenshots";
const routes = [
  "/",
  "/Account/Login",
  "/Account/Register",
  "/Investor",
  "/Stocks",
  "/Stocks/Details?ticker=NDFD",
  "/Portfolios",
  "/Portfolios/Details?id=1",
  "/Alerts",
  "/Reports",
  "/Analyst/Queue",
  "/Analyst/Result?ticker=CLOG",
  "/Analyst/Manual",
  "/Analyst/Activities",
  "/Analyst/Statements",
  "/Analyst/Statements/Add",
  "/Analyst/Standards",
  "/Admin/Users",
  "/Admin/Standards",
  "/Admin/Companies",
  "/Admin/Stocks",
];

(async () => {
  fs.mkdirSync(screenshots, { recursive: true });
  const browser = await chromium.launch({ headless: true });
  const page = await browser.newPage({
    viewport: { width: 1440, height: 1000 },
  });
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  for (const width of [1440, 390, 320]) {
    await page.setViewportSize({ width, height: 1000 });
    for (const route of routes) {
      const response = await page.goto(base + route);
      assert.equal(response.status(), 200, route);
      assert.equal(
        await page.evaluate(
          () => document.documentElement.scrollWidth > innerWidth + 1,
        ),
        false,
        `page overflow: ${width} ${route}`,
      );
    }
    await page.goto(base + "/Investor");
    await page.screenshot({
      path: `${screenshots}/dashboard-${width}.png`,
      fullPage: true,
    });
  }
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto(base + "/");
  await page.keyboard.press("Tab");
  assert.equal(
    await page.evaluate(() => document.activeElement.textContent.trim()),
    "Skip to content",
  );
  await page.screenshot({ path: `${screenshots}/welcome.png`, fullPage: true });
  await page.getByRole("link", { name: "Sign up", exact: false }).click();
  await page.getByRole("button", { name: "Create account" }).click();
  await page.getByText("Enter your full name.", { exact: true }).waitFor();
  await page.goto(base + "/Stocks");
  await page.getByLabel("Search", { exact: true }).fill("CLOG");
  await page.getByRole("button", { name: "Apply filters" }).click();
  await page.locator("tbody a").first().click();
  assert.match(await page.locator("h1").textContent(), /Cairo Logistics/);
  await page
    .getByRole("link", { name: "Add to portfolio", exact: true })
    .click();
  assert.equal(
    await page.locator("#add-transaction").evaluate((dialog) => dialog.open),
    true,
  );
  assert.equal(await page.locator("#Input_Ticker").inputValue(), "CLOG");
  await page.getByRole("button", { name: "Cancel", exact: true }).click();
  await page
    .getByText("Transaction preview cancelled. No transaction was saved.", {
      exact: true,
    })
    .waitFor();
  await page
    .getByRole("button", { name: "Add transaction", exact: true })
    .click();
  await page.getByLabel("Sell", { exact: true }).check();
  await page.getByLabel("Quantity", { exact: true }).fill("1");
  await page
    .getByRole("button", { name: "Preview transaction", exact: true })
    .click();
  await page
    .getByText(
      "You cannot sell more shares than this sample portfolio holds.",
      { exact: true },
    )
    .first()
    .waitFor();
  assert.equal(
    await page.locator("#add-transaction").evaluate((dialog) => dialog.open),
    true,
  );
  await page.getByLabel("Buy", { exact: true }).check();
  await page
    .getByRole("button", { name: "Preview transaction", exact: true })
    .click();
  await page
    .getByRole("status")
    .filter({ hasText: "Demo preview: Buy" })
    .waitFor();
  await page
    .getByRole("link", { name: "Generate report", exact: true })
    .click();
  assert.equal(await page.locator("#Target").inputValue(), "1");
  await page.getByLabel("Stock", { exact: true }).check();
  await page.locator("#Target").selectOption("NDFD");
  await page.getByRole("button", { name: "Generate report preview" }).click();
  await page.getByRole("status").waitFor();
  await page.goto(base + "/Analyst/Queue");
  await page
    .getByRole("link", { name: "Review Cairo Logistics", exact: true })
    .click();
  await page
    .getByLabel("Justification", { exact: true })
    .fill(
      "This is a sufficiently detailed fictional explanation for the course demo.",
    );
  await page.locator("#ruling-confirm").focus();
  await page.keyboard.press("ArrowDown");
  assert.equal(await page.locator("#ruling-override").isChecked(), true);
  await page
    .getByRole("button", { name: "Preview ruling", exact: true })
    .click();
  await page.getByRole("status").waitFor();
  await page.goto(base + "/Analyst/Standards");
  await page
    .getByRole("button", { name: "New standard version", exact: true })
    .click();
  assert.equal(
    await page.locator("#new-version").evaluate((dialog) => dialog.open),
    true,
  );
  await page.keyboard.press("Escape");
  assert.equal(
    await page.locator("#new-version").evaluate((dialog) => dialog.open),
    false,
  );
  await page.goto(base + "/Admin/Standards");
  assert.equal(await page.locator("button,form").count(), 0);
  await page.screenshot({
    path: `${screenshots}/admin-standards.png`,
    fullPage: true,
  });
  assert.deepEqual(errors, [], "JavaScript errors");
  await browser.close();
  console.log(
    "PASS: 21 routes at 1440/390/320px; navigation, visible keyboard entry, account errors, stock-to-modal ticker, Buy/Sell validation/cancel, report scope, ruling keyboard controls, standards dialog, read-only Admin; no document overflow or JS errors",
  );
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
