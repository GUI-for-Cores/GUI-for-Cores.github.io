// This demo never connects to a core running on the visitor's computer.
const direct = "🎯 全球直连";
const select = "🚀 节点选择";
const reject = "🛑 全球拦截";
const fallback = "🐟 漏网之鱼";
const nodes = ["新加坡", "日本", "美国", "香港"].flatMap((region) => {
  return [1, 2, 3, 4].map((n) => region + "0" + n);
});

const proxies = {};
function add(name, type, all) {
  proxies[name] = {
    id: name,
    name,
    type,
    alive: true,
    history: [{ delay: 23 }],
    udp: true,
    extra: {},
    ...(all && { all, now: all[0] }),
  };
}

add("DIRECT", "Direct");
add("REJECT", "Reject");
add("REJECT-DROP", "RejectDrop");
add("PASS", "Pass");
add("COMPATIBLE", "Compatible");
for (const node of nodes) add(node, "Shadowsocks");
add(select, "Selector", nodes);
add(direct, "Selector", ["DIRECT", select]);
add(reject, "Selector", ["REJECT", "DIRECT"]);
add(fallback, "Selector", [select, direct]);
add("GLOBAL", "Selector", ["DIRECT", "REJECT", select, direct, reject, fallback, ...nodes]);

const config = {
  mode: "rule",
  port: 0,
  "socks-port": 0,
  "mixed-port": 20112,
  "redir-port": 0,
  "tproxy-port": 0,
  tun: { enable: false, device: "", stack: "System" },
  "allow-lan": false,
  "log-level": "info",
  ipv6: false,
};

export const getApiEndpoint = () => ({
  host: "demo.invalid",
  port: 20113,
  baseUrl: "https://demo.invalid",
  secret: "",
});
export const probeApiAvailability = async () => true;
export const getConfigs = async () => structuredClone(config);
export const setConfigs = async (changes) => Object.assign(config, changes);
export const getProxies = async () => ({ proxies });
export const getProviders = async () => ({
  providers: {
    default: {
      name: "default",
      type: "Proxy",
      vehicleType: "Compatible",
      proxies: ["DIRECT", "REJECT", select, direct, reject, fallback].map((key) => proxies[key]),
    },
  },
});
export const useProxy = async (group, proxy) => {
  if (proxies[group]?.all?.includes(proxy)) proxies[group].now = proxy;
};
export const getProxyDelay = async () => ({ delay: 23 });
export const getConnections = async () => ({ connections: [], uploadTotal: 0, downloadTotal: 0 });
export const deleteConnection = async () => {};
export const deleteGroupFixed = async () => {};
export const updateGEO = async () => {};
export const initWebsocket = () => {};
export const destroyWebsocket = () => {};
export const onLogs = () => () => {};
export const onMemory = onLogs;
export const onConnections = onLogs;
export const onTraffic = onLogs;
