#!/usr/bin/env python3
"""
Interface web minimale pour suivre la reconstruction RAID.

- Expose uniquement:
  - /        : page d'affichage
  - /status  : statut JSON (progression + ETA)
- Rafraichissement automatique toutes les 2 minutes.
- Liaison par defaut sur 127.0.0.1 pour limiter la surface d'exposition.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
from http.server import BaseHTTPRequestHandler, HTTPServer

HTML_PAGE = """<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Etat Reconstruction RAID</title>
  <style>
    :root {
      --bg: #0f172a;
      --panel: #111827;
      --accent: #22c55e;
      --accent-soft: #14532d;
      --warn: #f59e0b;
      --text: #e5e7eb;
      --muted: #94a3b8;
      --track: #1f2937;
      --border: #1e293b;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      min-height: 100vh;
      font-family: ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      color: var(--text);
      background:
        radial-gradient(circle at 20% 20%, #1d4ed8 0%, transparent 45%),
        radial-gradient(circle at 80% 70%, #065f46 0%, transparent 45%),
        var(--bg);
      display: grid;
      place-items: center;
      padding: 24px;
    }
    .card {
      width: min(680px, 100%);
      background: linear-gradient(180deg, rgba(17,24,39,0.95), rgba(15,23,42,0.95));
      border: 1px solid var(--border);
      border-radius: 16px;
      padding: 22px;
      box-shadow: 0 18px 40px rgba(0, 0, 0, 0.35);
    }
    h1 {
      margin: 0 0 6px 0;
      font-size: clamp(1.25rem, 3.5vw, 1.9rem);
      letter-spacing: 0.02em;
    }
    .subtitle {
      margin: 0 0 16px 0;
      color: var(--muted);
      font-size: 0.95rem;
    }
    .row {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 12px;
      margin-top: 12px;
    }
    .metric {
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 12px;
      background: rgba(15, 23, 42, 0.6);
    }
    .label {
      font-size: 0.82rem;
      color: var(--muted);
      margin-bottom: 6px;
      text-transform: uppercase;
      letter-spacing: 0.05em;
    }
    .value {
      font-size: 1.05rem;
      font-weight: 700;
      word-break: break-word;
    }
    .progress-wrap {
      margin-top: 16px;
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 12px;
      background: rgba(15, 23, 42, 0.6);
    }
    .progress-track {
      height: 18px;
      width: 100%;
      background: var(--track);
      border-radius: 999px;
      overflow: hidden;
      border: 1px solid #334155;
    }
    .progress-bar {
      height: 100%;
      width: 0%;
      background: linear-gradient(90deg, var(--accent-soft), var(--accent));
      transition: width 0.4s ease;
    }
    .status {
      margin-top: 10px;
      color: var(--muted);
      font-size: 0.92rem;
    }
    .pill {
      display: inline-block;
      padding: 5px 9px;
      border-radius: 999px;
      border: 1px solid var(--border);
      background: rgba(34, 197, 94, 0.12);
      color: #86efac;
      font-size: 0.78rem;
      margin-bottom: 6px;
    }
    .pill.warn {
      background: rgba(245, 158, 11, 0.16);
      color: #fcd34d;
    }
    .footer {
      margin-top: 14px;
      font-size: 0.78rem;
      color: var(--muted);
    }
    .capacity-wrap {
      margin-top: 16px;
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 12px;
      background: rgba(15, 23, 42, 0.6);
    }
    .capacity-grid {
      margin: 8px 0 0 0;
      display: grid;
      grid-template-columns: repeat(3, minmax(0, 1fr));
      gap: 8px;
    }
    .capacity-item {
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 8px 10px;
      background: rgba(2, 6, 23, 0.6);
    }
    .capacity-title {
      font-weight: 700;
      font-size: 0.92rem;
      margin-bottom: 4px;
    }
    .capacity-text {
      color: var(--muted);
      font-size: 0.9rem;
      line-height: 1.4;
    }
    @media (max-width: 640px) {
      .row { grid-template-columns: 1fr; }
      .capacity-grid { grid-template-columns: 1fr; }
    }
  </style>
</head>
<body>
  <main class="card" aria-live="polite">
    <h1>Reconstruction RAID</h1>
    <p class="subtitle">Affichage lecture seule, mise a jour toutes les 2 minutes.</p>

    <div id="mode" class="pill">Chargement...</div>

    <section class="row">
      <article class="metric">
        <div class="label">Tableau RAID</div>
        <div id="array" class="value">-</div>
      </article>
      <article class="metric">
        <div class="label">Operation</div>
        <div id="operation" class="value">-</div>
      </article>
      <article class="metric">
        <div class="label">Progression</div>
        <div id="progress-text" class="value">-</div>
      </article>
      <article class="metric">
        <div class="label">Temps restant estime</div>
        <div id="eta" class="value">-</div>
      </article>
      <article class="metric">
        <div class="label">Fin estimee (heure locale)</div>
        <div id="completion-local" class="value">-</div>
      </article>
    </section>

    <section class="progress-wrap">
      <div class="label">Barre de progression</div>
      <div class="progress-track" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow="0">
        <div id="progress-bar" class="progress-bar"></div>
      </div>
      <div id="speed" class="status">Vitesse: -</div>
    </section>

    <section class="capacity-wrap">
      <div class="label">Resume capacite RAID</div>
      <div class="capacity-grid">
        <article class="capacity-item">
          <div class="capacity-title">Avant (6x14TB RAID5)</div>
          <div class="capacity-text">Capacite brute: 84 TB<br>Capacite utile: 70 TB</div>
        </article>
        <article class="capacity-item">
          <div class="capacity-title">Apres (8x14TB RAID6)</div>
          <div class="capacity-text">Capacite brute: 112 TB<br>Capacite utile: 84 TB</div>
        </article>
        <article class="capacity-item">
          <div class="capacity-title">Evolution</div>
          <div class="capacity-text">Gain utile: +14 TB<br>Soit +20.0%</div>
        </article>
      </div>
    </section>

    <div id="last-update" class="footer">Derniere mise a jour: -</div>
  </main>

  <script>
    const REFRESH_MS = 120000;

    function byId(id) {
      return document.getElementById(id);
    }

    function formatPercent(value) {
      if (value === null || value === undefined) return "-";
      return `${Number(value).toFixed(1)}%`;
    }

    async function loadStatus() {
      try {
        const response = await fetch('/status', { cache: 'no-store' });
        if (!response.ok) {
          throw new Error(`HTTP ${response.status}`);
        }

        const data = await response.json();

        byId('array').textContent = data.array || '-';
        byId('operation').textContent = data.operation || '-';
        byId('eta').textContent = data.eta || '-';
        byId('speed').textContent = `Vitesse: ${data.speed || '-'}`;
        byId('progress-text').textContent = formatPercent(data.progress_percent);
        byId('last-update').textContent = `Derniere mise a jour: ${data.updated_at}`;

        const completionLocalEl = byId('completion-local');
        if (data.estimated_completion_utc) {
          const completionDate = new Date(data.estimated_completion_utc);
          if (!Number.isNaN(completionDate.getTime())) {
            completionLocalEl.textContent = completionDate.toLocaleString();
          } else {
            completionLocalEl.textContent = '-';
          }
        } else {
          completionLocalEl.textContent = '-';
        }

        const progress = Number(data.progress_percent || 0);
        byId('progress-bar').style.width = `${Math.max(0, Math.min(100, progress))}%`;

        const track = document.querySelector('.progress-track');
        if (track) {
          track.setAttribute('aria-valuenow', String(progress || 0));
        }

        const modeEl = byId('mode');
        if (data.in_progress) {
          modeEl.textContent = 'Reconstruction en cours';
          modeEl.classList.remove('warn');
        } else {
          modeEl.textContent = 'Aucune reconstruction detectee';
          modeEl.classList.add('warn');
        }

      } catch (error) {
        byId('mode').textContent = 'Erreur de lecture du statut';
        byId('mode').classList.add('warn');
      }
    }

    loadStatus();
    setInterval(loadStatus, REFRESH_MS);
  </script>
</body>
</html>
"""

OPERATION_RE = re.compile(r"\b(recovery|resync|reshape|check)\b", re.IGNORECASE)
PROGRESS_RE = re.compile(r"=\s*([0-9]+(?:\.[0-9]+)?)%")
ETA_RE = re.compile(r"finish=([^\s]+)")
SPEED_RE = re.compile(r"speed=([^\s]+)")
ARRAY_RE = re.compile(r"^(md\d+)\s*:")


def eta_to_seconds(eta_raw: str) -> int | None:
  match = re.match(r"^\s*([0-9]+(?:\.[0-9]+)?)([a-zA-Z]+)?\s*$", eta_raw)
  if not match:
    return None

  value = float(match.group(1))
  unit = (match.group(2) or "min").lower()

  if unit.startswith("sec") or unit == "s":
    factor = 1
  elif unit.startswith("min") or unit == "m":
    factor = 60
  elif unit.startswith("hour") or unit.startswith("hr") or unit == "h":
    factor = 3600
  else:
    return None

  return int(value * factor)


def parse_mdstat() -> dict:
  now_local = dt.datetime.now()
  now_utc = dt.datetime.now(dt.timezone.utc)
  result = {
    "in_progress": False,
    "array": "-",
    "operation": "-",
    "progress_percent": None,
    "eta": "-",
    "speed": "-",
    "estimated_completion_utc": None,
    "updated_at": now_local.strftime("%Y-%m-%d %H:%M:%S"),
    "updated_at_utc": now_utc.isoformat(),
  }

  try:
    with open("/proc/mdstat", "r", encoding="utf-8") as f:
      lines = [line.rstrip("\n") for line in f]
  except OSError:
    return result

  arrays: list[dict] = []
  index = 0

  while index < len(lines):
    line = lines[index].strip()
    match_array = ARRAY_RE.match(line)
    if not match_array:
      index += 1
      continue

    array_name = match_array.group(1)
    array_data = {
      "name": array_name,
      "progress_line": "",
    }

    index += 1
    while index < len(lines):
      candidate = lines[index].strip()
      if not candidate:
        break
      if ARRAY_RE.match(candidate):
        index -= 1
        break

      if OPERATION_RE.search(candidate) or "finish=" in candidate or "speed=" in candidate:
        array_data["progress_line"] = candidate

      index += 1

    arrays.append(array_data)
    index += 1

  if not arrays:
    return result

  target = arrays[0]
  for item in arrays:
    if item["progress_line"]:
      target = item
      break

  result["array"] = target["name"]

  progress_line = target["progress_line"]
  if not progress_line:
    return result

  op_match = OPERATION_RE.search(progress_line)
  if not op_match:
    return result

  result["in_progress"] = True
  result["operation"] = op_match.group(1).lower()

  progress = PROGRESS_RE.search(progress_line)
  if progress:
    try:
      result["progress_percent"] = float(progress.group(1))
    except ValueError:
      result["progress_percent"] = None

  eta = ETA_RE.search(progress_line)
  if eta:
    eta_raw = eta.group(1)
    result["eta"] = eta_raw
    eta_seconds = eta_to_seconds(eta_raw)
    if eta_seconds is not None:
      result["estimated_completion_utc"] = (now_utc + dt.timedelta(seconds=eta_seconds)).isoformat()

  speed = SPEED_RE.search(progress_line)
  if speed:
    result["speed"] = speed.group(1)

  return result


class RaidStatusHandler(BaseHTTPRequestHandler):
    server_version = "RaidStatusServer/1.0"

    def _send_security_headers(self) -> None:
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header(
            "Content-Security-Policy",
            "default-src 'none'; "
            "style-src 'unsafe-inline'; "
            "script-src 'unsafe-inline'; "
            "connect-src 'self'; "
            "img-src 'none'; "
            "base-uri 'none'; "
            "form-action 'none'; "
            "frame-ancestors 'none'",
        )

    def do_GET(self) -> None:
        if self.path == "/":
            payload = HTML_PAGE.encode("utf-8")
            self.send_response(200)
            self._send_security_headers()
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return

        if self.path == "/status":
            payload = json.dumps(parse_mdstat(), ensure_ascii=True).encode("utf-8")
            self.send_response(200)
            self._send_security_headers()
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return

        self.send_response(404)
        self._send_security_headers()
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.end_headers()
        self.wfile.write(b"Not Found")

    def log_message(self, format: str, *args) -> None:
        # Evite d'afficher les chemins demandes en clair dans les logs.
        return


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Interface web minimale de suivi RAID")
    parser.add_argument("--host", default="127.0.0.1", help="Adresse d'ecoute (defaut: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8765, help="Port d'ecoute (defaut: 8765)")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    server = HTTPServer((args.host, args.port), RaidStatusHandler)
    print(f"Interface RAID disponible sur http://{args.host}:{args.port}")
    print("Routes actives: / et /status")
    server.serve_forever()


if __name__ == "__main__":
    main()
