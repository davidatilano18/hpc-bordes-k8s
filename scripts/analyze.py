"""Análisis del barrido: speedup, eficiencia, fracción serial (Amdahl) y desbalance.

Lee resultados/tiempos.csv (36 corridas) y genera en resultados/:
  tabla_rendimiento.csv / .md   T(p), S(p), E(p), f e I promedio por estrategia y paralelismo
  speedup.png, eficiencia.png, desbalance.png
  costo_por_foto.png y costo_por_foto.md   ¿el tamaño del archivo predice el costo? (pregunta 2)
  indices_block.md                         índices más lentos con block (pregunta 1)

Uso: python scripts/analyze.py
"""
import csv
import json
import statistics as st
from collections import defaultdict
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

RAIZ = Path(__file__).resolve().parents[1]
RES = RAIZ / "resultados"
ESTRATEGIAS = ["block", "cyclic", "lpt"]
COLORES = {"block": "#2a6fdb", "cyclic": "#e07a1f", "lpt": "#2f9e44"}


def leer_tiempos():
    grupos = defaultdict(list)
    with open(RES / "tiempos.csv", newline="", encoding="utf-8") as fh:
        for f in csv.DictReader(fh):
            grupos[(f["estrategia"], int(f["parallelism"]))].append(f)
    return grupos


def tabla_rendimiento(grupos):
    filas = []
    for e in ESTRATEGIAS:
        ps = sorted(p for (ee, p) in grupos if ee == e)
        if 1 not in ps:
            continue
        t1 = st.mean(float(f["T_s"]) for f in grupos[(e, 1)])
        for p in ps:
            corr = grupos[(e, p)]
            T = st.mean(float(f["T_s"]) for f in corr)
            S = t1 / T
            E = S / p
            f_serial = (1 / S - 1 / p) / (1 - 1 / p) if p > 1 else None
            filas.append({
                "estrategia": e, "p": p, "repeticiones": len(corr),
                "T_s": round(T, 2), "T_desv_s": round(st.pstdev(float(f["T_s"]) for f in corr), 2),
                "S": round(S, 3), "E": round(E, 3),
                "f": round(f_serial, 3) if f_serial is not None else "",
                "I": round(st.mean(float(f["desbalance_I"]) for f in corr), 3),
                "arranque_s": round(st.mean(float(f["arranque_s"]) for f in corr), 2),
                "list_s": round(st.mean(float(f["list_seconds_medio"]) for f in corr), 3),
            })
    return filas


def escribir_tabla(filas):
    campos = list(filas[0])
    with open(RES / "tabla_rendimiento.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=campos)
        w.writeheader()
        w.writerows(filas)
    lineas = ["| Estrategia | p | T(p) [s] | S(p) | E(p) | f | I | Arranque [s] |",
              "|---|---|---|---|---|---|---|---|"]
    for r in filas:
        lineas.append(f"| {r['estrategia']} | {r['p']} | {r['T_s']} ± {r['T_desv_s']} | {r['S']} | {r['E']} | "
                      f"{r['f'] if r['f'] != '' else '—'} | {r['I']} | {r['arranque_s']} |")
    (RES / "tabla_rendimiento.md").write_text("\n".join(lineas) + "\n", encoding="utf-8")
    # Versión LaTeX (filas de la tabla) para el reporte técnico.
    tex = []
    for r in filas:
        tex.append(f"{r['estrategia']} & {r['p']} & {r['T_s']:.1f} & {r['S']:.2f} & {r['E']:.2f} & "
                   f"{'--' if r['f'] == '' else format(r['f'], '.3f')} & {r['I']:.3f} \\\\")
    (RES / "tabla_rendimiento.tex").write_text("\n".join(tex) + "\n", encoding="utf-8")


def graficas(filas):
    ps = sorted({r["p"] for r in filas})
    for metrica, archivo, etiqueta in (("S", "speedup.png", "Speedup S(p)"),
                                       ("E", "eficiencia.png", "Eficiencia E(p)"),
                                       ("I", "desbalance.png", "Desbalance I = max(t) / media(t)")):
        fig, ax = plt.subplots(figsize=(6.4, 4.2))
        for e in ESTRATEGIAS:
            rr = [r for r in filas if r["estrategia"] == e]
            ax.plot([r["p"] for r in rr], [r[metrica] for r in rr], "o-", color=COLORES[e], label=e)
        if metrica == "S":
            ax.plot(ps, ps, "--", color="gray", label="ideal (S = p)")
        if metrica == "E":
            ax.axhline(1, ls="--", color="gray", label="ideal (E = 1)")
            ax.set_ylim(0, 1.3)
        if metrica == "I":
            ax.axhline(1, ls="--", color="gray", label="reparto perfecto (I = 1)")
        ax.set_xscale("log", base=2)
        ax.set_xticks(ps, [str(p) for p in ps])
        ax.set_xlabel("Pods en paralelo, p")
        ax.set_ylabel(etiqueta)
        ax.grid(alpha=0.3)
        ax.legend()
        fig.tight_layout()
        fig.savefig(RES / archivo, dpi=150)
        plt.close(fig)


def costo_por_foto():
    """Pregunta 2: correlación del tiempo por foto con el tamaño del archivo y con los megapíxeles."""
    candidatos = sorted((RES / "corridas").glob("*-r1/resultados.csv"))
    if not candidatos:
        return
    datos = []
    with open(candidatos[0], newline="", encoding="utf-8") as fh:
        for f in csv.DictReader(fh):
            if not f["error"]:
                datos.append((int(f["bytes"]) / 1e6, float(f["megapixeles"]), float(f["ms"])))
    mb, mp, ms = (np.array(c) for c in zip(*datos))
    r_mb = np.corrcoef(mb, ms)[0, 1]
    r_mp = np.corrcoef(mp, ms)[0, 1]
    # Spearman (correlación de rangos): no la distorsionan los pocos tiempos atípicos.
    rango = lambda x: np.argsort(np.argsort(x))
    rs_mb = np.corrcoef(rango(mb), rango(ms))[0, 1]
    rs_mp = np.corrcoef(rango(mp), rango(ms))[0, 1]
    fig, axs = plt.subplots(1, 2, figsize=(10, 4))
    axs[0].scatter(mb, ms, s=4, alpha=0.4, color="#2a6fdb")
    axs[0].set_xlabel("Tamaño del archivo [MB]")
    axs[0].set_title(f"Tamaño vs. tiempo (Pearson {r_mb:.2f}, Spearman {rs_mb:.2f})")
    axs[1].scatter(mp, ms, s=4, alpha=0.4, color="#2f9e44")
    axs[1].set_xlabel("Megapíxeles")
    axs[1].set_title(f"Megapíxeles vs. tiempo (Pearson {r_mp:.2f}, Spearman {rs_mp:.2f})")
    for ax in axs:
        ax.set_ylabel("Tiempo por foto [ms]")
        ax.set_ylim(0, 120)          # recorta los pocos atípicos (se reportan en el .md)
        ax.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(RES / "costo_por_foto.png", dpi=150)
    plt.close(fig)
    texto = [f"Fuente: {candidatos[0].relative_to(RAIZ).as_posix()} ({len(ms)} fotos)",
             f"- Correlación tamaño de archivo vs. ms: r = {r_mb:.3f}",
             f"- Correlación megapíxeles vs. ms: r = {r_mp:.3f}",
             f"- Spearman tamaño vs. ms: {rs_mb:.3f}; megapíxeles vs. ms: {rs_mp:.3f}",
             f"- Fotos de más de 100 ms: {(ms > 100).sum()} ({(ms > 100).mean() * 100:.1f} %)",
             f"- Tamaño: {mb.min():.3f} a {mb.max():.3f} MB (mediana {np.median(mb):.3f})",
             f"- Megapíxeles: {mp.min():.3f} a {mp.max():.3f} (mediana {np.median(mp):.3f})",
             f"- Tiempo: {ms.min():.1f} a {ms.max():.1f} ms (mediana {np.median(ms):.1f})"]
    (RES / "costo_por_foto.md").write_text("\n".join(texto) + "\n", encoding="utf-8")


def indices_block():
    """Pregunta 1: qué índices tardaron más con el reparto por bloques y qué fotos les tocaron."""
    lineas = []
    for estrategia in ESTRATEGIAS:
        ruta = RES / "corridas" / f"{estrategia}-p8-r1" / "summary.json"
        if not ruta.exists():
            continue
        s = json.loads(ruta.read_text(encoding="utf-8"))
        idx = sorted(s["por_indice"], key=lambda r: -r["compute_seconds"])
        lineas.append(f"## {estrategia} (p = 8, repetición 1): I = {s['desbalance_I']}\n")
        lineas.append("| Índice | Nodo | Fotos | MB | Cómputo [s] |\n|---|---|---|---|---|")
        for r in idx:
            lineas.append(f"| {r['indice']} | {r['nodo']} | {r['fotos']} | {r['bytes'] / 1e6:.1f} | "
                          f"{r['compute_seconds']:.2f} |")
        lineas.append("")
    if lineas:
        (RES / "indices_block.md").write_text("\n".join(lineas), encoding="utf-8")


def desglose():
    """Pregunta 4: en qué se va el tiempo de cada tarea (arranque del pod, listado y cómputo).

    Para cada corrida, el tiempo "pagado" es T(p) * p (segundos-pod). Se reparte entre las 16 tareas:
    listado y cómputo salen de los JSON de cada pod; el resto es creación y arranque del pod,
    espera del controlador del Job y tiempo ocioso de los huecos.
    """
    acum = defaultdict(lambda: defaultdict(list))
    with open(RES / "tiempos.csv", newline="", encoding="utf-8") as fh:
        for f in csv.DictReader(fh):
            ruta = RES / "corridas" / f["corrida"] / "summary.json"
            if not ruta.exists():
                continue
            s = json.loads(ruta.read_text(encoding="utf-8"))
            p, T, n = int(f["parallelism"]), float(f["T_s"]), len(s["por_indice"])
            lista = sum(r["list_seconds"] for r in s["por_indice"]) / n
            comp = sum(r["compute_seconds"] for r in s["por_indice"]) / n
            acum[p]["listado"].append(lista)
            acum[p]["computo"].append(comp)
            acum[p]["arranque"].append(T * p / n - lista - comp)
    ps = sorted(acum)
    partes = [("arranque", "Arranque del pod y huecos", "#adb5bd"),
              ("listado", "Listado de la carpeta", "#e07a1f"),
              ("computo", "Cómputo (bordes)", "#2a6fdb")]
    fig, ax = plt.subplots(figsize=(6.4, 3.6))
    base = np.zeros(len(ps))
    lineas = ["| p | Arranque y huecos [s] | Listado [s] | Cómputo [s] | Total por tarea [s] |",
              "|---|---|---|---|---|"]
    valores = {k: np.array([st.mean(acum[p][k]) for p in ps]) for k, _, _ in partes}
    for k, nombre, color in partes:
        ax.bar([str(p) for p in ps], valores[k], bottom=base, color=color, label=nombre)
        base += valores[k]
    for i, p in enumerate(ps):
        lineas.append(f"| {p} | {valores['arranque'][i]:.2f} | {valores['listado'][i]:.2f} | "
                      f"{valores['computo'][i]:.2f} | {base[i]:.2f} |")
    ax.set_xlabel("Pods en paralelo, p")
    ax.set_ylabel("Segundos por tarea (T·p / 16)")
    ax.legend(fontsize=8)
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(RES / "desglose_tiempo.png", dpi=150)
    plt.close(fig)
    (RES / "desglose_tiempo.md").write_text("\n".join(lineas) + "\n", encoding="utf-8")


def main():
    filas = tabla_rendimiento(leer_tiempos())
    escribir_tabla(filas)
    graficas(filas)
    costo_por_foto()
    indices_block()
    desglose()
    print((RES / "tabla_rendimiento.md").read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
