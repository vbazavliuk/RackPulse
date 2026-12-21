// RackPulse Widget for Scriptable (iOS — Forever App Store, No $99/yr, No SideStore)
// Supports Small, Medium (Single & Multi-Server), and Large (Single & Multi-Server)
// Backends: rackpulse-agent, glances, beszel, netdata
//
// Widget Parameter examples:
//   "" or "Homelab"   -> Single server (first server or matching name)
//   "multi" or "all"  -> Multi-server dashboard (Medium: up to 3, Large: up to 6)

const CONFIG_FILE = "rackpulse-servers.json";
const SHORTCUT_POWER_NAME = "RackPulse Power";

const DEFAULT_CONFIG = {
  servers: [
    {
      name: "Homelab",
      host: "100.64.0.10",
      port: 7311,
      tls: false,
      type: "agent", // "agent" | "glances" | "beszel" | "netdata"
      token: "REPLACE_WITH_YOUR_RACKPULSE_TOKEN",
      allowPower: true
    }
  ]
};

// MARK: - Config Loading

function loadConfig() {
  const fm = FileManager.local();
  const path = fm.joinPath(fm.documentsDirectory(), CONFIG_FILE);
  if (!fm.fileExists(path)) {
    fm.writeString(path, JSON.stringify(DEFAULT_CONFIG, null, 2));
    return DEFAULT_CONFIG;
  }
  try {
    return JSON.parse(fm.readString(path));
  } catch (e) {
    return DEFAULT_CONFIG;
  }
}

// MARK: - Metric Fetching

async function fetchMetrics(server) {
  const scheme = server.tls ? "https" : "http";
  const base = `${scheme}://${server.host}:${server.port}`;
  const start = Date.now();

  try {
    let url = `${base}/v1/metrics`;
    if (server.type === "glances") url = `${base}/api/4/all`;
    else if (server.type === "beszel") url = `${base}/api/collections/systems/records/${server.systemId || server.name}`;
    else if (server.type === "netdata") url = `${base}/api/v1/allmetrics?format=json`;

    const req = new Request(url);
    req.timeoutInterval = 7;
    if (server.token) {
      req.headers = { Authorization: `Bearer ${server.token}` };
    }

    const json = await req.loadJSON();
    const latencyMs = Date.now() - start;
    return normalizeMetrics(server, json, latencyMs);
  } catch (err) {
    return {
      name: server.name,
      isOnline: false,
      error: String(err.message || err),
      cpu: 0,
      ramPct: 0,
      ramUsed: 0,
      ramTotal: 0,
      diskPct: 0,
      diskUsed: 0,
      diskTotal: 0
    };
  }
}

function normalizeMetrics(server, data, latencyMs) {
  if (server.type === "glances") {
    const ramUsed = data.mem?.used || 0;
    const ramTotal = data.mem?.total || 1;
    const fs = (data.fs || []).find(f => f.mnt_point === "/") || (data.fs || [])[0] || {};
    const diskUsed = fs.used || 0;
    const diskTotal = fs.size || 1;
    const temp = (data.sensors || []).find(s => s.type === "temperature_core")?.value ?? null;
    return {
      name: server.name,
      isOnline: true,
      latencyMs,
      cpu: data.cpu?.total || 0,
      tempC: temp,
      load: data.load ? `${data.load.min1.toFixed(2)} ${data.load.min5.toFixed(2)}` : null,
      ramUsed,
      ramTotal,
      ramPct: (ramUsed / ramTotal) * 100,
      diskUsed,
      diskTotal,
      diskPct: (diskUsed / diskTotal) * 100,
      netRx: null,
      netTx: null,
      uptime: null
    };
  }

  if (server.type === "beszel") {
    const info = data.info || {};
    const gb = 1073741824;
    const ramTotal = (info.m || 0) * gb;
    const diskTotal = (info.d || 0) * gb;
    return {
      name: server.name,
      isOnline: (data.status || "up").toLowerCase() === "up",
      latencyMs,
      cpu: info.cpu || 0,
      tempC: info.t ?? null,
      load: null,
      ramUsed: ramTotal * ((info.mp || 0) / 100),
      ramTotal,
      ramPct: info.mp || 0,
      diskUsed: diskTotal * ((info.dp || 0) / 100),
      diskTotal,
      diskPct: info.dp || 0,
      netRx: null,
      netTx: null,
      uptime: info.u ?? null
    };
  }

  if (server.type === "netdata") {
    const dim = (c, d) => data?.[c]?.dimensions?.[d]?.value || 0;
    const cpu = Math.min(dim("system.cpu", "user") + dim("system.cpu", "system") + dim("system.cpu", "iowait"), 100);
    const ramUsed = dim("system.ram", "used") * 1048576;
    const ramTotal = (dim("system.ram", "used") + dim("system.ram", "free") + dim("system.ram", "cached") + dim("system.ram", "buffers")) * 1048576 || 1;
    const diskUsed = dim("disk_space._", "used") * 1073741824;
    const diskTotal = (dim("disk_space._", "used") + dim("disk_space._", "avail")) * 1073741824 || 1;
    return {
      name: server.name,
      isOnline: true,
      latencyMs,
      cpu,
      tempC: null,
      load: `${dim("system.load", "load1").toFixed(2)} ${dim("system.load", "load5").toFixed(2)}`,
      ramUsed,
      ramTotal,
      ramPct: (ramUsed / ramTotal) * 100,
      diskUsed,
      diskTotal,
      diskPct: (diskUsed / diskTotal) * 100,
      netRx: null,
      netTx: null,
      uptime: dim("system.uptime", "uptime") || null
    };
  }

  // Default: rackpulse-agent
  const ramUsed = data.ram_used_bytes || 0;
  const ramTotal = data.ram_total_bytes || 1;
  const diskUsed = data.disk_used_bytes || 0;
  const diskTotal = data.disk_total_bytes || 1;
  return {
    name: server.name,
    isOnline: true,
    latencyMs,
    cpu: data.cpu_percent || 0,
    tempC: data.cpu_temp_c ?? null,
    load: data.load_1 != null ? `${data.load_1.toFixed(2)} ${data.load_5.toFixed(2)} ${data.load_15.toFixed(2)}` : null,
    ramUsed,
    ramTotal,
    ramPct: (ramUsed / ramTotal) * 100,
    diskUsed,
    diskTotal,
    diskPct: (diskUsed / diskTotal) * 100,
    netRx: data.net_rx_bytes_per_sec ?? null,
    netTx: data.net_tx_bytes_per_sec ?? null,
    uptime: data.uptime_seconds ?? null
  };
}

// MARK: - Formatting & Colors

function severityColor(pct) {
  if (pct >= 85) return new Color("#FF453A");
  if (pct >= 60) return new Color("#FF9F0A");
  return new Color("#30D158");
}

function formatBytes(bytes) {
  const gb = bytes / 1073741824;
  if (gb >= 1000) return `${(gb / 1024).toFixed(1)}T`;
  if (gb >= 10) return `${gb.toFixed(0)}G`;
  if (gb >= 1) return `${gb.toFixed(1)}G`;
  return `${(bytes / 1048576).toFixed(0)}M`;
}

function formatRate(bps) {
  if (bps == null) return "—";
  const mb = bps / 1048576;
  if (mb >= 1) return `${mb.toFixed(1)} MB/s`;
  return `${(bps / 1024).toFixed(0)} KB/s`;
}

function formatUptime(sec) {
  if (sec == null) return "";
  const d = Math.floor(sec / 86400);
  const h = Math.floor((sec % 86400) / 3600);
  const m = Math.floor((sec % 3600) / 60);
  if (d > 0) return `${d}d ${h}h`;
  if (h > 0) return `${h}h ${m}m`;
  return `${m}m`;
}

function drawProgressBar(pct, width, height) {
  const ctx = new DrawContext();
  ctx.size = new Size(width, height);
  ctx.opaque = false;
  ctx.respectScreenScale = true;

  const bgPath = new Path();
  bgPath.addRoundedRect(new Rect(0, 0, width, height), height / 2, height / 2);
  ctx.setFillColor(Color.dynamic(new Color("#E5E5EA"), new Color("#2C2C2E")));
  ctx.addPath(bgPath);
  ctx.fillPath();

  const fillW = Math.max(height, (Math.min(Math.max(pct, 0), 100) / 100) * width);
  const fgPath = new Path();
  fgPath.addRoundedRect(new Rect(0, 0, fillW, height), height / 2, height / 2);
  ctx.setFillColor(severityColor(pct));
  ctx.addPath(fgPath);
  ctx.fillPath();

  return ctx.getImage();
}

function powerShortcutURL(action, serverName) {
  const input = encodeURIComponent(`${action}|${serverName}`);
  return `shortcuts://run-shortcut?name=${encodeURIComponent(SHORTCUT_POWER_NAME)}&input=text&text=${input}`;
}

// MARK: - UI Builders

function addMetricRow(parent, label, pct, detail, barWidth) {
  const row = parent.addStack();
  row.layoutVertically();
  row.spacing = 3;

  const top = row.addStack();
  top.centerAlignContent();
  const lbl = top.addText(label);
  lbl.font = Font.semiboldSystemFont(11);
  lbl.textColor = Color.dynamic(new Color("#3A3A3C"), new Color("#AEAEB2"));
  top.addSpacer();

  const val = top.addText(detail || `${pct.toFixed(0)}%`);
  val.font = Font.mediumMonospacedSystemFont(11);
  val.textColor = Color.dynamic(new Color("#1C1C1E"), new Color("#F2F2F7"));

  const img = row.addImage(drawProgressBar(pct, barWidth, 6));
  img.imageSize = new Size(barWidth, 6);
}

function addActionButton(parent, title, sfSymbol, colorHex, url) {
  const btn = parent.addStack();
  btn.layoutHorizontally();
  btn.centerAlignContent();
  btn.spacing = 4;
  btn.setPadding(6, 10, 6, 10);
  btn.cornerRadius = 8;
  btn.backgroundColor = Color.dynamic(new Color(colorHex, 0.14), new Color(colorHex, 0.24));
  btn.url = url;

  const sym = SFSymbol.named(sfSymbol);
  sym.applyFont(Font.semiboldSystemFont(11));
  const icon = btn.addImage(sym.image);
  icon.imageSize = new Size(12, 12);
  icon.tintColor = new Color(colorHex);

  const txt = btn.addText(title);
  txt.font = Font.semiboldSystemFont(11);
  txt.textColor = new Color(colorHex);
}

function buildSingleWidget(w, server, m, family) {
  const header = w.addStack();
  header.centerAlignContent();
  header.spacing = 6;

  const dot = header.addText("●");
  dot.font = Font.systemFont(10);
  dot.textColor = m.isOnline ? new Color("#30D158") : new Color("#FF453A");

  const title = header.addText(server.name);
  title.font = Font.boldSystemFont(family === "small" ? 13 : 15);
  title.lineLimit = 1;

  header.addSpacer();
  if (m.isOnline && m.uptime) {
    const up = header.addText(formatUptime(m.uptime));
    up.font = Font.mediumMonospacedSystemFont(10);
    up.textColor = Color.gray();
  }

  w.addSpacer(8);

  if (!m.isOnline) {
    const err = w.addText("Offline");
    err.font = Font.boldSystemFont(14);
    err.textColor = new Color("#FF453A");
    const msg = w.addText(m.error || "Unreachable");
    msg.font = Font.systemFont(10);
    msg.textColor = Color.gray();
    msg.lineLimit = 2;
    return;
  }

  const barW = family === "small" ? 128 : family === "medium" ? 290 : 290;
  const cpuDetail = m.tempC != null ? `${m.cpu.toFixed(0)}% · ${m.tempC.toFixed(0)}°C` : `${m.cpu.toFixed(0)}%`;
  const ramDetail = `${formatBytes(m.ramUsed)}/${formatBytes(m.ramTotal)} (${m.ramPct.toFixed(0)}%)`;
  const diskDetail = `${formatBytes(m.diskUsed)}/${formatBytes(m.diskTotal)} (${m.diskPct.toFixed(0)}%)`;

  addMetricRow(w, "CPU", m.cpu, cpuDetail, barW);
  w.addSpacer(6);
  addMetricRow(w, "RAM", m.ramPct, family === "small" ? `${m.ramPct.toFixed(0)}% · ${formatBytes(m.ramUsed)}` : ramDetail, barW);
  w.addSpacer(6);
  addMetricRow(w, "DISK", m.diskPct, family === "small" ? `${m.diskPct.toFixed(0)}% · ${formatBytes(m.diskUsed)}` : diskDetail, barW);

  if (family === "large") {
    w.addSpacer(10);
    const meta = w.addStack();
    meta.spacing = 12;
    if (m.load) {
      const l = meta.addText(`Load: ${m.load}`);
      l.font = Font.mediumMonospacedSystemFont(10);
      l.textColor = Color.gray();
    }
    if (m.netRx != null) {
      const n = meta.addText(`↓ ${formatRate(m.netRx)}  ↑ ${formatRate(m.netTx)}`);
      n.font = Font.mediumMonospacedSystemFont(10);
      n.textColor = Color.gray();
    }
  }

  if (family !== "small") {
    w.addSpacer();
    const actions = w.addStack();
    actions.spacing = 8;
    addActionButton(actions, "Refresh", "arrow.clockwise", "#0A84FF", "scriptable:///run/RackPulseWidget");
    if (server.allowPower) {
      addActionButton(actions, "Reboot", "arrow.triangle.2.circlepath", "#FF9F0A", powerShortcutURL("reboot", server.name));
      addActionButton(actions, "Shutdown", "power", "#FF453A", powerShortcutURL("shutdown", server.name));
    }
  }
}

function buildMultiWidget(w, servers, metricsList, family) {
  const maxRows = family === "medium" ? 3 : 6;
  const header = w.addStack();
  const title = header.addText("RackPulse");
  title.font = Font.boldSystemFont(14);
  header.addSpacer();
  const onlineCount = metricsList.filter(m => m.isOnline).length;
  const badge = header.addText(`${onlineCount}/${servers.length} online`);
  badge.font = Font.mediumMonospacedSystemFont(11);
  badge.textColor = onlineCount === servers.length ? new Color("#30D158") : new Color("#FF9F0A");

  w.addSpacer(8);

  servers.slice(0, maxRows).forEach((srv, idx) => {
    const m = metricsList[idx];
    const row = w.addStack();
    row.centerAlignContent();
    row.spacing = 6;

    const dot = row.addText("●");
    dot.font = Font.systemFont(9);
    dot.textColor = m.isOnline ? new Color("#30D158") : new Color("#FF453A");

    const name = row.addText(srv.name);
    name.font = Font.semiboldSystemFont(12);
    name.lineLimit = 1;
    row.addSpacer();

    if (m.isOnline) {
      const stats = row.addText(`C ${m.cpu.toFixed(0)}%  R ${m.ramPct.toFixed(0)}%  D ${m.diskPct.toFixed(0)}%`);
      stats.font = Font.mediumMonospacedSystemFont(11);
      stats.textColor = Color.dynamic(new Color("#1C1C1E"), new Color("#E5E5EA"));
    } else {
      const off = row.addText("OFFLINE");
      off.font = Font.boldSystemFont(10);
      off.textColor = new Color("#FF453A");
    }

    if (idx < Math.min(servers.length, maxRows) - 1) {
      w.addSpacer(family === "medium" ? 6 : 10);
    }
  });
}

// MARK: - Main

async function main() {
  const cfg = loadConfig();
  const servers = cfg.servers || [];
  const param = (args.widgetParameter || "").trim();
  const family = config.widgetFamily || "medium";

  const w = new ListWidget();
  w.setPadding(14, 14, 14, 14);
  w.backgroundColor = Color.dynamic(new Color("#FFFFFF"), new Color("#1C1C1E"));
  w.refreshAfterDate = new Date(Date.now() + 5 * 60 * 1000);

  if (servers.length === 0) {
    w.addText("No servers configured in rackpulse-servers.json");
  } else if ((param.toLowerCase() === "multi" || param.toLowerCase() === "all") && family !== "small") {
    const results = await Promise.all(servers.map(fetchMetrics));
    buildMultiWidget(w, servers, results, family);
  } else {
    const selected = servers.find(s => s.name.toLowerCase() === param.toLowerCase()) || servers[0];
    const m = await fetchMetrics(selected);
    buildSingleWidget(w, selected, m, family);
  }

  if (config.runsInWidget) {
    Script.setWidget(w);
  } else {
    await w.presentMedium();
  }
  Script.complete();
}

await main();
