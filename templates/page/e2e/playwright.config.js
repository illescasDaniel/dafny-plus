import { defineConfig } from "@playwright/test";

export default defineConfig({
  testDir: ".",
  fullyParallel: true,
  use: {
    trace: "retain-on-failure",
    // The Chrome that is installed. Without one: leave this out, and run `npx playwright install`.
    ...(process.env.CHROME ? { launchOptions: { executablePath: process.env.CHROME } } : { channel: "chrome" }),
  },
});
