"""Parte 4: compara el proyecto en kind contra el clúster real con el mismo dataset.

Lee resultados/tiempos.csv (kind) y examen/resultados/tiempos-cluster.csv (clúster) y genera en
examen/resultados/:
  comparacion.csv / comparacion.md        T(p), S(p), E(p) y fotos/s por entorno, estrategia y p
  comparacion-kind-vs-cluster.png         T, S y E de los dos entornos en la misma figura
  desglose-por-tarea.md                   arranque, listado y cómputo por tarea en cada entorno
  cuello-de-botella.md                    CPU de cada nodo durante las corridas (kubectl top nodes)

Uso: python examen/scripts/comparar.py
"""
import csv
import json
import statistics as st
from collections import defaultdict
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

RAIZ = Path(__file__).resolve().parents[2]
KIND = RAIZ / "resultados"
CLUS = RAIZ / "examen" / "resultados"
ESTRATEGIAS = ["block", "lpt"]                     # las dos que pide el examen
ENTORNOS = {"kind": (KIND / "tiempos.csv", KIND / "corridas"),
            "clúster": (CLUS / "tiempos-cluster.csv", CLUS / "corridas")}
ESTILO = {"kind": "-", "clúster": "--"}
COLOR = {"block": "#2a6fdb", "lpt": "#2f9e44"}


def leer(ruta):
    g = defaultdict(list)
    if ruta.exists():
        with open(ruta, newline="", encoding="utf-8") as fh:
            for f in csv.DictReader(fh):
                if f["estrategia"] in ESTRATEGIAS:
                    g[(f["estrategia"], int(f["parallelism"]))].append(f)
    return g


def metricas():
    filas = []
    for entorno, (ruta, _) in ENTORNOS.items():
        g = leer(ruta)
        for e in ESTRATEGIAS:
            ps = sorted(p for (ee, p) in g if ee == e)
            if 1 not in ps:
                continue
            t1 = st.mean(float(f["T_s"]) for f in g[(e, 1)])
            for p in ps:
                T = st.mean(float(f["T_s"]) for f in g[(e, p)])
                fotos = 5000  # COCO 2017 val
                filas.append({"entorno": entorno, "estrategia": e, "p": p, "repeticiones": len(g[(e, p)]),
                              "T_s": round(T, 1), "S": round(t1 / T, 2), "E": round(t1 / T / p, 2),
                              "fotos_por_s": round(fotos / T, 1)})
    return filas


def grafica(filas):
    fig, axs = plt.subplots(1, 3, figsize=(13, 4))
    for (entorno, e) in [(a, b) for a in ENTORNOS for b in ESTRATEGIAS]:
        rr = [r for r in filas if r["entorno"] == entorno and r["estrategia"] == e]
        if not rr:
            continue
        ps = [r["p"] for r in rr]
        for ax, m in zip(axs, ("T_s", "S", "E")):
            ax.plot(ps, [r[m] for r in rr], ESTILO[entorno], marker="o", color=COLOR[e], label=f"{e} · {entorno}")
    todos = sorted({r["p"] for r in filas})
    axs[1].plot(todos, todos, ":", color="gray", label="ideal")
    axs[2].axhline(1, ls=":", color="gray")
    for ax, et in zip(axs, ("Tiempo de pared T(p) [s]", "Speedup S(p)", "Eficiencia E(p)")):
        ax.set_xlabel("Pods en paralelo, p")
        ax.set_ylabel(et)
        ax.set_xticks(todos)
        ax.grid(alpha=0.3)
    axs[0].legend(fontsize=8)
    fig.suptitle("kind (una laptop, línea continua) contra el clúster real (línea discontinua) — COCO 2017")
    fig.tight_layout()
    CLUS.mkdir(parents=True, exist_ok=True)
    fig.savefig(CLUS / "comparacion-kind-vs-cluster.png", dpi=150)
    plt.close(fig)


def desglose():
    """Costo medio por tarea: T*p/16 separado en arranque, listado y cómputo (como en el reporte de kind)."""
    lineas = ["| Entorno | p | Arranque y huecos [s] | Listado [s] | Cómputo [s] | Total por tarea [s] |",
              "|---|---|---|---|---|---|"]
    for entorno, (ruta, corridas) in ENTORNOS.items():
        acum = defaultdict(lambda: defaultdict(list))
        for (e, p), lista in leer(ruta).items():
            for f in lista:
                sj = corridas / f["corrida"] / "summary.json"
                if not sj.exists():
                    continue
                s = json.loads(sj.read_text(encoding="utf-8"))
                n = len(s["por_indice"])
                L = sum(r["list_seconds"] for r in s["por_indice"]) / n
                C = sum(r["compute_seconds"] for r in s["por_indice"]) / n
                acum[p]["L"].append(L); acum[p]["C"].append(C)
                acum[p]["A"].append(float(f["T_s"]) * p / n - L - C)
        for p in sorted(acum):
            a, l, c = (st.mean(acum[p][k]) for k in "ALC")
            lineas.append(f"| {entorno} | {p} | {a:.2f} | {l:.2f} | {c:.2f} | {a + l + c:.2f} |")
    (CLUS / "desglose-por-tarea.md").write_text("\n".join(lineas) + "\n", encoding="utf-8")


def cuello_de_botella():
    """CPU por nodo durante cada corrida del clúster, a partir de recursos.txt (kubectl top nodes)."""
    corridas = ENTORNOS["clúster"][1]
    if not corridas.exists():
        return
    por_p = defaultdict(lambda: defaultdict(list))
    for d in sorted(corridas.iterdir()):
        r = d / "recursos.txt"
        if not r.exists():
            continue
        p = int(d.name.split("-p")[1].split("-")[0])
        for linea in r.read_text(encoding="utf-8").splitlines():
            partes = linea.split()
            if len(partes) >= 4 and partes[3].endswith("%"):
                por_p[p][partes[1]].append(int(partes[3].rstrip("%")))
    lineas = ["CPU de cada nodo (kubectl top nodes cada 5 s): promedio y máximo en % de su capacidad.", "",
              "| p | Nodo | CPU media | CPU máxima |", "|---|---|---|---|"]
    for p in sorted(por_p):
        for nodo, v in sorted(por_p[p].items()):
            lineas.append(f"| {p} | {nodo} | {st.mean(v):.0f} % | {max(v)} % |")
    (CLUS / "cuello-de-botella.md").write_text("\n".join(lineas) + "\n", encoding="utf-8")


def main():
    filas = metricas()
    if not filas:
        raise SystemExit("no hay datos")
    CLUS.mkdir(parents=True, exist_ok=True)
    with open(CLUS / "comparacion.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(filas[0]))
        w.writeheader()
        w.writerows(filas)
    md = ["| Entorno | Estrategia | p | T(p) [s] | S(p) | E(p) | Fotos/s |", "|---|---|---|---|---|---|---|"]
    md += [f"| {r['entorno']} | {r['estrategia']} | {r['p']} | {r['T_s']} | {r['S']} | {r['E']} | {r['fotos_por_s']} |"
           for r in filas]
    (CLUS / "comparacion.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    grafica(filas)
    desglose()
    cuello_de_botella()
    print("\n".join(md))


if __name__ == "__main__":
    main()
