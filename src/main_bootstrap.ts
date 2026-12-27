import { app, dialog } from "electron";
import fs from "node:fs";
import path from "node:path";
import log from "electron-log";
// @ts-ignore electron-squirrel-startup does not provide TypeScript declarations
import started from "electron-squirrel-startup";
import { DEFAULT_MODEL } from "./brand";

const logger = log.scope("main_bootstrap");

// Clean preview: in development the app runtime opens DevTools on launch (and
// reloads once they are ready). Close DevTools on that first auto-open so the
// window shows only Cipher. The View > Toggle Developer Tools menu item still
// works afterwards. Set DYAD_OPEN_DEVTOOLS=1 to keep DevTools open on launch.
const keepDevToolsClosedOnLaunch =
  process.env.NODE_ENV === "development" &&
  process.env.DYAD_OPEN_DEVTOOLS !== "1";
if (keepDevToolsClosedOnLaunch) {
  let pendingLaunchWindow = true;
  app.on("browser-window-created", (_event, window) => {
    if (!pendingLaunchWindow) return;
    pendingLaunchWindow = false;
    window.webContents.once("devtools-opened", () => {
      // Let the open finish first. The runtime's own reload (300 ms later)
      // still runs, so its first-load handling stays the same.
      setImmediate(() => {
        if (!window.isDestroyed()) {
          window.webContents.closeDevTools();
        }
      });
    });
  });
}

// Cipher default AI provider: a fresh install starts on the Cipher default
// model (see ./brand) instead of Auto. The settings file is seeded here, before
// the app runtime loads, so the first settings read picks the default up.
// Existing settings files are never changed. The user-data path mirrors
// getUserDataPath() in src/paths/paths.ts.
function seedDefaultModelForNewInstall(): void {
  try {
    const devUserDataDir = process.env.DYAD_DEV_USER_DATA_DIR?.trim();
    const userDataDir =
      process.env.NODE_ENV === "development"
        ? devUserDataDir
          ? path.resolve(devUserDataDir)
          : path.resolve("./userData")
        : app.getPath("userData");
    const settingsFile = path.join(userDataDir, "user-settings.json");
    if (fs.existsSync(settingsFile)) {
      return;
    }
    fs.mkdirSync(userDataDir, { recursive: true });
    fs.writeFileSync(
      settingsFile,
      JSON.stringify(
        {
          selectedModel: { ...DEFAULT_MODEL },
          // Keep first-session detection the same as the built-in defaults.
          hasRunBefore: false,
        },
        null,
        2,
      ),
    );
    logger.info(
      `Seeded new settings with the default model: ${DEFAULT_MODEL.provider}/${DEFAULT_MODEL.name}`,
    );
  } catch (error) {
    logger.error("Could not seed the default model for a new install:", error);
  }
}

function getErrorSummary(error: unknown): string {
  const messages: string[] = [];
  const seen = new Set<unknown>();
  let current = error;
  while (current != null && !seen.has(current)) {
    seen.add(current);
    messages.push(current instanceof Error ? current.message : String(current));
    current = current instanceof Error ? current.cause : undefined;
  }
  return messages.join("\nCaused by: ").slice(0, 1_000);
}

function reportRuntimeLoadFailure(error: unknown): void {
  logger.error("Failed to load the Dyad application runtime:", error);
  const logPath = log.transports.file.getFile().path;
  dialog.showErrorBox(
    "Dyad failed to start",
    `The application runtime could not be loaded.\n\nError: ${getErrorSummary(error)}\n\nDetails were written to:\n${logPath}\n\nPlease share this error and log file when contacting support.`,
  );
  app.exit(1);
}

// Squirrel expects install/update hooks to exit quickly. Keep this entry point
// free of application imports so those hooks cannot start normal Dyad services.
if (started) {
  app.quit();
} else {
  // Unit tests run in plain Node, where there is no Electron user-data path.
  if (process.versions.electron) {
    seedDefaultModelForNewInstall();
  }
  // Forge emits the main target as CommonJS, so Vite lowers this import to a
  // microtask-scheduled require. That still evaluates main's pre-ready
  // registrations before Electron can deliver the ready event on a later turn.
  const runtimeLoad = import("./main");
  void Promise.race([
    runtimeLoad.then(() => "runtime-loaded" as const),
    app.whenReady().then(() => "app-ready" as const),
  ])
    .then((first) => {
      if (first === "app-ready") {
        throw new Error(
          "Electron became ready before the application runtime completed its pre-ready registrations",
        );
      }
    })
    .catch(reportRuntimeLoadFailure);
}
