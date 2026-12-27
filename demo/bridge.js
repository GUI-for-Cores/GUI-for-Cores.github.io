// Browser implementation of the public frontend bridge. No native IPC or OS access.
const appName = import.meta.env.VITE_APP_TITLE;
const basePath = new URL(".", location.href).pathname;
const success = async () => "Success";
const unsupported = async () => {
  throw new Error("This action requires the desktop app.");
};

export async function GetEnv(key) {
  if (key) return "";
  return {
    appName,
    appId: appName,
    appVersion: import.meta.env.VITE_APP_VERSION,
    appPath: basePath + appName,
    basePath,
    dataDir: basePath + "data",
    os: "darwin",
    arch: "arm64",
    isPrivileged: false,
    args: [],
    launchArgs: [],
  };
}
export const IsStartup = async () => true;
export const WindowReloadApp = () => location.reload();
export const RestartApp = WindowReloadApp;
export const ExitApp = unsupported;
export const WindowGetSize = async () => ({ w: innerWidth, h: innerHeight });
export const WindowGetPosition = async () => ({ x: 0, y: 0 });
export const WindowIsFullscreen = async () => false;
export const WindowIsMaximised = WindowIsFullscreen;
export const WindowIsMinimised = WindowIsFullscreen;
export const WindowSetPosition = success;
export const WindowSetSize = success;
export const WindowSetAlwaysOnTop = success;
export const WindowToggleMaximise = success;
export const WindowHide = success;
export const WindowMinimise = success;
export const WindowShow = success;
export const ShowMainWindow = success;
export const UpdateTrayAndMenus = success;
export const UpdateTray = success;
export const UpdateTrayMenus = success;
export const IsNotificationAvailable = async () => false;
export const RequestNotificationAuthorization = IsNotificationAvailable;
export const Notify = unsupported;
export const ClipboardGetText = () => navigator.clipboard.readText();
export const ClipboardSetText = async (text) => {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
};

const listeners = new Map();
export function EventsOn(name, fn) {
  if (!listeners.has(name)) listeners.set(name, new Set());
  const group = listeners.get(name);
  group.add(fn);
  return () => group.delete(fn);
}
export function EventsOnce(name, fn) {
  const off = EventsOn(name, (...args) => {
    off();
    fn(...args);
  });
  return off;
}
export const EventsOff = (...names) => names.forEach((name) => listeners.delete(name));
export const EventsOffAll = () => listeners.clear();
export async function EventsEmit(name, ...args) {
  for (const fn of [...(listeners.get(name) ?? [])]) fn(...args);
}

// Keep the two demos' virtual files separate, including on delete and move.
const fileKey = (path) => (path.startsWith(basePath) ? path : basePath + path);
export const AbsolutePath = async (path) => fileKey(path);
export const FileExists = async (path) => localStorage.getItem(fileKey(path)) !== null;
export async function ReadFile(path) {
  const value = localStorage.getItem(fileKey(path));
  if (value === null) throw new Error("File not found: " + path);
  return value;
}
export async function WriteFile(path, content) {
  localStorage.setItem(fileKey(path), content);
  return "Success";
}
export async function RemoveFile(path) {
  const key = fileKey(path);
  for (const item of Object.keys(localStorage)) {
    if (item === key || item.startsWith(key + "/")) localStorage.removeItem(item);
  }
  return "Success";
}
export const CopyFile = async (from, to) => WriteFile(to, await ReadFile(from));
export async function MoveFile(from, to) {
  if (fileKey(from) === fileKey(to)) return "Success";
  await CopyFile(from, to);
  return RemoveFile(from);
}
export async function ReadDir(path) {
  const prefix = fileKey(path).replace(/\/$/, "") + "/";
  const entries = new Map();
  for (const key of Object.keys(localStorage)) {
    if (!key.startsWith(prefix)) continue;
    const [name, child] = key.slice(prefix.length).split("/");
    entries.set(name, { name, isDir: child !== undefined });
  }
  return [...entries.values()];
}
export const MakeDir = success;
export const Chmod = success;
export const UnzipZIPFile = unsupported;
export const UnzipGZFile = unsupported;
export const UnzipTarGZFile = unsupported;
export async function BrowserOpenURL(url) {
  if (url === "data/locales") url = import.meta.env.VITE_APP_LOCALES_URL;
  if (/^https?:\/\//i.test(url)) {
    window.open(url, "_blank", "noopener,noreferrer");
    return;
  }
  const file = new Blob([await ReadFile(url)], { type: "text/plain;charset=utf-8" });
  const link = URL.createObjectURL(file);
  window.open(link, "_blank", "noopener");
  setTimeout(() => URL.revokeObjectURL(link), 60000);
}
export const OpenURI = BrowserOpenURL;
export function OpenDir(path) {
  if (path === "data/locales") return BrowserOpenURL(path);
  window.Plugins.message.info("Opening folders requires the desktop app.");
}

export const GetInterfaces = async () => ["eth0", "WLAN0"];
export const GetInterfaceAddresses = async () => [];
export const GetSystemProxyBypass = async () => "";
let proxy = "";
export const GetSystemProxy = async () => proxy;
export async function SetSystemProxy(enabled, server) {
  proxy = enabled ? "http://" + server : "";
  return "Success";
}
export const SetSystemDNS = success;

const requests = new Map();
export async function Requests({
  method = "GET",
  url,
  headers,
  body,
  options = {},
  autoTransformBody = true,
}) {
  const rules = "https://github.com/GUI-for-Cores/Ruleset-Hub/releases/download/latest/";
  if (url === rules + "meta-full.json" || url === rules + "sing-full.json") {
    // Both ruleset stores parse the release asset as text themselves.
    url = url.slice(rules.length);
    autoTransformBody = false;
  }
  if (
    url === "https://github.com/MetaCubeX/mihomo/releases/download/Prerelease-Alpha/version.txt"
  ) {
    return { status: 200, body: "alpha-xxxxxxx", headers: {} };
  }
  const controller = new AbortController();
  const id = options.CancelId;
  if (id) {
    if (!requests.has(id)) requests.set(id, new Set());
    requests.get(id).add(controller);
  }
  try {
    const res = await fetch(url, {
      method,
      headers,
      signal: controller.signal,
      body: /^(GET|HEAD)$/i.test(method)
        ? undefined
        : typeof body === "string"
          ? body
          : JSON.stringify(body),
    });
    const type = res.headers.get("content-type") ?? "";
    let data = await res.text();
    if (autoTransformBody && type.includes("application/json") && data) {
      try {
        data = JSON.parse(data);
      } catch {
        /* Keep non-JSON responses as text. */
      }
    }
    return {
      status: res.status,
      headers: { ...Object.fromEntries(res.headers), "Content-Type": type },
      body: data,
    };
  } finally {
    if (id) {
      const group = requests.get(id);
      group.delete(controller);
      if (!group.size) requests.delete(id);
    }
  }
}
export const HttpGet = (url, headers, options) => Requests({ url, headers, options });
export function HttpPost(url, headers, body, options) {
  return Requests({ method: "POST", url, headers, body, options });
}
export const HttpCancel = async (id) => {
  for (const controller of requests.get(id) ?? []) controller.abort();
};
export const Download = unsupported;
export const Upload = unsupported;

export async function Exec(path, args = []) {
  if (path === "bash" || path === "scutil") return "";
  if (path.startsWith("data/mihomo/") && args.includes("-v")) {
    const version = path.endsWith("-alpha") ? "alpha-xxxxxxx" : "v1.19.14";
    return "Mihomo Meta " + version + " darwin arm64\nUse tags: with_gvisor";
  }
  if (path.startsWith("data/sing-box/") && args.includes("version")) {
    const version = path.endsWith("-latest") ? "1.11.0-beta.24" : "1.10.7";
    return "sing-box version " + version + "\n\nEnvironment: darwin/arm64\nTags: with_clash_api";
  }
  return unsupported();
}

let core;
export async function ExecBackground(path, args, onOut, onEnd) {
  if (!/^data\/(mihomo|sing-box)\//.test(path)) return unsupported();
  core = { name: path.split("/").pop(), pid: 1001, onEnd };
  return core.pid;
}
export const ProcessInfo = async (pid) => (core?.pid === pid ? core.name : "");
export const ProcessMemory = async () => 0;
export async function KillProcess(pid) {
  if (core?.pid !== pid) return unsupported();
  const { onEnd } = core;
  core = undefined;
  await onEnd?.("");
  return "Success";
}
