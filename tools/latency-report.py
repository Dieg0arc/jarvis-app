#!/usr/bin/env python3
"""Informe de línea base (WP0.6): latencia por etapa desde latency.log y memoria del Mac.

Uso:
  python3 -I tools/latency-report.py                      # solo latencia (Markdown por stdout)
  python3 -I tools/latency-report.py --memoria 600        # además muestrea la memoria 600 s (cada 30 s)
  python3 -I tools/latency-report.py --log RUTA --dias 7

latency.log solo contiene tiempos y tamaños (`<ISO> <etapa> <segundos>s <extra>`), nunca el contenido de lo que hablas.
El muestreo de memoria solo lee contadores del sistema (`sysctl`, `vm_stat`, `ps`); no toca datos de nadie.
"""
import argparse
import datetime
import os
import re
import statistics
import subprocess
import sys
import time

LOG = os.path.expanduser("~/Projects/openjarvis-local/latency.log")
LINE = re.compile(r"^(\S+) (\S+) ([0-9.]+)s ?(.*)$")


def pct(vals, p):
    s = sorted(vals)
    if not s:
        return float("nan")
    k = (len(s) - 1) * p / 100
    lo, hi = int(k), min(int(k) + 1, len(s) - 1)
    return s[lo] + (s[hi] - s[lo]) * (k - lo)


def leer(path, dias):
    corte = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=dias)
    por_etapa, por_ruta, desde, hasta = {}, {}, None, None
    with open(path, encoding="utf-8", errors="replace") as f:
        for linea in f:
            m = LINE.match(linea.strip())
            if not m:
                continue
            try:
                t = datetime.datetime.fromisoformat(m.group(1).replace("Z", "+00:00"))
            except ValueError:
                continue
            if t < corte:
                continue
            desde = t if desde is None or t < desde else desde
            hasta = t if hasta is None or t > hasta else hasta
            etapa, seg, extra = m.group(2), float(m.group(3)), m.group(4)
            por_etapa.setdefault(etapa, []).append(seg)
            if etapa == "respuesta-completa":
                r = re.search(r"ruta=(\S+)", extra)
                por_ruta.setdefault(r.group(1) if r else "?", []).append(seg)
    return por_etapa, por_ruta, desde, hasta


def tabla(titulo, datos):
    out = [f"| {titulo} | n | p50 | p90 | máx |", "|---|---:|---:|---:|---:|"]
    for k in sorted(datos, key=lambda k: -len(datos[k])):
        v = datos[k]
        out.append(f"| `{k}` | {len(v)} | {pct(v, 50):.2f} s | {pct(v, 90):.2f} s | {max(v):.2f} s |")
    return "\n".join(out)


def sh(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=20).stdout
    except Exception:
        return ""


def muestra():
    swap = re.search(r"used = ([0-9.]+)M", sh("sysctl", "vm.swapusage"))
    libre = re.search(r"free percentage: (\d+)%", sh("memory_pressure"))
    vm = sh("vm_stat")
    swapouts = re.search(r"Swapouts:\s+(\d+)", vm)
    rss = {}
    for linea in sh("ps", "-axo", "rss=,comm=").splitlines():
        kb, _, cmd = linea.strip().partition(" ")
        if not kb.isdigit():
            continue
        for clave, patron in (("ollama", "llama-server|/ollama"), ("jarvis", "/Jarvis.app/"), ("brave", "Brave"), ("docker", "docker|com.docker"),
                              ("claude", "claude|Claude Helper"), ("node", "/node"), ("warp", "[Ww]arp")):
            if re.search(patron, cmd):
                rss[clave] = rss.get(clave, 0) + int(kb)
    return {
        "swap_mb": float(swap.group(1)) if swap else float("nan"),
        "libre_pct": int(libre.group(1)) if libre else -1,
        "swapouts": int(swapouts.group(1)) if swapouts else -1,
        "rss_mb": {k: v / 1024 for k, v in rss.items()},
    }


def informe_memoria(segundos):
    muestras, fin = [], time.time() + segundos
    while True:
        muestras.append(muestra())
        if time.time() >= fin:
            break
        time.sleep(30)
    swaps = [m["swap_mb"] for m in muestras]
    libres = [m["libre_pct"] for m in muestras]
    so = [m["swapouts"] for m in muestras]
    claves = sorted({k for m in muestras for k in m["rss_mb"]})
    out = [f"Muestreo de {segundos} s, {len(muestras)} muestras (cada 30 s). Carga: la que había abierta en el Mac en ese momento.", "",
           "| Medida | Inicio | Fin | Mín | Máx |", "|---|---:|---:|---:|---:|",
           f"| Swap usado (MB) | {swaps[0]:.0f} | {swaps[-1]:.0f} | {min(swaps):.0f} | {max(swaps):.0f} |",
           f"| Memoria libre del sistema (%) | {libres[0]} | {libres[-1]} | {min(libres)} | {max(libres)} |",
           f"| Swapouts acumulados | {so[0]} | {so[-1]} | {min(so)} | {max(so)} |", "",
           "| Proceso(s) | RSS medio (MB) | RSS máx (MB) |", "|---|---:|---:|"]
    for k in claves:
        vals = [m["rss_mb"].get(k, 0) for m in muestras]
        out.append(f"| {k} | {statistics.mean(vals):.0f} | {max(vals):.0f} |")
    crecimiento = swaps[-1] - swaps[0]
    out += ["", f"Crecimiento de swap en la ventana: **{crecimiento:+.0f} MB**; swapouts nuevos: **{so[-1] - so[0]}**."]
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", default=LOG)
    ap.add_argument("--dias", type=float, default=7)
    ap.add_argument("--memoria", type=int, default=0, help="segundos de muestreo de memoria (0 = no)")
    a = ap.parse_args()
    if not os.path.exists(a.log):
        print(f"No existe {a.log}", file=sys.stderr)
        sys.exit(1)
    etapas, rutas, desde, hasta = leer(a.log, a.dias)
    if etapas:
        print(f"Generado: {datetime.datetime.now().astimezone().isoformat(timespec='seconds')} · Fuente: `latency.log` "
              f"({sum(len(v) for v in etapas.values())} registros, {desde:%Y-%m-%d} → {hasta:%Y-%m-%d} UTC). "
              f"**Incluye las autopruebas** (usan el modelo real).\n")
    else:
        print("latency.log sin registros en la ventana.\n")
    print(tabla("Etapa", etapas))
    print("\nLa etapa `respuesta-completa` por ruta de decisión (`orden` = pasó por el modelo; el resto las decide el código):\n")
    print(tabla("Ruta", rutas))
    if a.memoria:
        print("\n## Memoria\n")
        print(informe_memoria(a.memoria))


if __name__ == "__main__":
    main()
