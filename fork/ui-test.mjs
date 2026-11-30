// Browser test for this fork's change: archive and unarchive from the item table's actions menu.
// Runs against a fresh Homebox with registration open (it registers its own user).
//   HB_URL=http://127.0.0.1:7745 [EXPECT_VERSION=v0.27.1+archive] node ui-test.mjs
// Needs the playwright package and Chromium. Exits 1 on any failed check.
import { chromium } from "playwright";

const B = process.env.HB_URL ?? "http://127.0.0.1:7745";
const A = B + "/api/v1";
const user = { name: "Test", email: "test@example.com", password: "test-password-123" };
// Unique per run, so the test also works against an instance it has used before.
const run = Math.random().toString(36).slice(2, 8);
const item = n => `${n} widget ${run}`;
let failed = 0;
const check = (what, ok, detail) => {
  const line = `${ok ? "ok  " : "FAIL"} ${what}${detail ? ": " + detail : ""}`;
  console.log(line);
  // In GitHub Actions, also report failures as annotations, which are readable without the log.
  if (!ok && process.env.GITHUB_ACTIONS) console.log(`::error title=ui-test::${line.replace(/\n/g, " ")}`);
  if (!ok) failed++;
};
const api = async (method, path, body, token) => {
  const r = await fetch(A + path, {
    method,
    headers: { "Content-Type": "application/json", ...(token ? { Authorization: token } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  return r.json().catch(() => null);
};

const status = await api("GET", "/status");
if (process.env.EXPECT_VERSION) {
  check("version", status.build.version === process.env.EXPECT_VERSION, status.build.version);
}

await api("POST", "/users/register", user);
const token = (await api("POST", "/users/login", { username: user.email, password: user.password })).token;
const types = await api("GET", "/entity-types", null, token);
const itemType = types.find(t => !t.isLocation).id;
const locType = types.find(t => t.isLocation).id;
const shelf = await api("POST", "/entities", { name: "Shelf", entityTypeId: locType, quantity: 1 }, token);
for (const n of ["Alpha", "Beta", "Gamma"]) {
  await api("POST", "/entities", { name: item(n), entityTypeId: itemType, parentId: shelf.id, quantity: 1 }, token);
}
const state = async () =>
  (await api("GET", `/entities?pageSize=50&includeArchived=true&q=${run}`, null, token)).items
    .map(e => `${e.name.split(" ")[0]}=${e.archived}`)
    .sort()
    .join(" ");

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1400, height: 900 } });
try {
  await page.goto(B + "/");
  await page.waitForLoadState("networkidle");
  await page.fill("input[type=email], input[name=email], #email", user.email).catch(async () => {
    await page.getByLabel(/email|user/i).first().fill(user.email);
  });
  await page.fill("input[type=password]", user.password);
  await page.getByRole("button", { name: /log ?in|sign ?in/i }).first().click();
  await page.waitForURL(/home/, { timeout: 30000 });
  await page.waitForLoadState("networkidle");
  check("no update notice", !(await page.getByText("New Version Available").isVisible()));

  const open = async query => {
    await page.goto(B + "/search?" + query);
    await page.waitForLoadState("networkidle");
    await page.getByRole("button", { name: /^table$/i }).first().click({ timeout: 30000 });
    await page.locator("tbody tr", { hasText: run }).first().waitFor({ timeout: 30000 });
    await page.waitForLoadState("networkidle");
  };
  const openMenu = async locator => {
    await locator.click();
    await page.getByRole("menuitem").first().waitFor({ timeout: 10000 });
  };
  const waitForToast = async text =>
    page.locator("[data-sonner-toast]", { hasText: text }).first().waitFor({ timeout: 15000 }).catch(() => {});
  const settled = async want => {
    for (let i = 0; i < 20 && (await state()) !== want; i++) await page.waitForTimeout(500);
    return state();
  };
  const archiveEntries = async () =>
    (await page.getByRole("menuitem").allInnerTexts()).map(s => s.trim()).filter(s => /rchive/.test(s)).join(", ");
  const select = async names => {
    for (const n of names) await page.locator("tbody tr", { hasText: item(n) }).getByRole("checkbox").click();
  };
  const toast = async () => (await page.locator("[data-sonner-toast]").allInnerTexts()).join(" | ");

  await open(`q=${run}`);
  await select(["Alpha", "Beta"]);
  await openMenu(page.locator("thead").getByRole("button", { name: /open menu/i }));
  check("menu for two unarchived rows", (await archiveEntries()) === "Archive Selected Items", await archiveEntries());
  await page.getByRole("menuitem", { name: "Archive Selected Items" }).click();
  await waitForToast("Items archived");
  check("archive toast", (await toast()).includes("Items archived"), await toast());
  const archived = await settled("Alpha=true Beta=true Gamma=false");
  check("archived in database", archived === "Alpha=true Beta=true Gamma=false", archived);

  await open(`archived=true&q=${run}`);
  await openMenu(page.locator("tbody tr", { hasText: item("Alpha") }).getByRole("button", { name: /open menu/i }));
  check("menu for an archived row", (await archiveEntries()) === "Unarchive Item", await archiveEntries());
  await page.getByRole("menuitem", { name: "Unarchive Item" }).click();
  await waitForToast("Items unarchived");
  const unarchived = await settled("Alpha=false Beta=true Gamma=false");
  check("unarchived in database", unarchived === "Alpha=false Beta=true Gamma=false", unarchived);

  await open(`archived=true&q=${run}`);
  await select(["Beta", "Gamma"]);
  await openMenu(page.locator("thead").getByRole("button", { name: /open menu/i }));
  check(
    "menu for a mixed selection",
    (await archiveEntries()) === "Archive Selected Items, Unarchive Selected Items",
    await archiveEntries()
  );
} catch (e) {
  check("browser steps", false, `${e.message.split("\n")[0]} (at ${page.url()})`);
  await page.screenshot({ path: "ui-test-failure.png" }).catch(() => {});
} finally {
  await browser.close();
}
process.exit(failed ? 1 : 0);
