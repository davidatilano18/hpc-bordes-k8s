"""Genera la tabla LaTeX de T(p), S(p), E(p) y fotos/s desde examen/resultados/comparacion.csv
y la inserta en main.tex en lugar de la marca %TABLA% (o de la tabla anterior)."""
import csv
import re
from pathlib import Path

AQUI = Path(__file__).resolve().parent
filas = list(csv.DictReader(open(AQUI.parent / "resultados" / "comparacion.csv", encoding="utf-8")))
idx = {(f["entorno"], f["estrategia"], f["p"]): f for f in filas}
ps = sorted({int(f["p"]) for f in filas})

lineas = [r"% TABLA-INICIO",
          r"\begin{table}[H]\centering\small",
          r"\caption{T(p) en segundos, speedup, eficiencia y fotos por segundo (kind: promedio de 3 repeticiones; clúster: 1).}",
          r"\label{tab:comp}",
          r"\begin{tabular}{@{}ll" + "r" * len(ps) + "@{}}",
          r"\toprule",
          r"Estrategia & Métrica & " + " & ".join(f"$p={p}$" for p in ps) + r"\\",
          r"\midrule"]
for est in ("block", "lpt"):
    for ent in ("kind", "clúster"):
        for met, col in (("T", "T_s"), ("S", "S"), ("E", "E"), ("fotos/s", "fotos_por_s")):
            vals = []
            for p in ps:
                f = idx.get((ent, est, str(p)))
                vals.append(f[col] if f and f.get(col) not in (None, "") else "--")
            lineas.append(f"{est} & {met} ({ent}) & " + " & ".join(vals) + r"\\")
    lineas.append(r"\midrule" if est == "block" else r"\bottomrule")
lineas += [r"\end{tabular}", r"\end{table}", r"% TABLA-FIN"]
bloque = "\n".join(lineas)

tex = (AQUI / "main.tex").read_text(encoding="utf-8")
if "% TABLA-INICIO" in tex:
    tex = re.sub(r"% TABLA-INICIO.*?% TABLA-FIN", lambda m: bloque, tex, flags=re.S)
else:
    tex = tex.replace("%TABLA%", bloque)
(AQUI / "main.tex").write_text(tex, encoding="utf-8")
print("tabla con", len(filas), "filas")
