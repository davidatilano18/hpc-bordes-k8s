"""Une las salidas de los pods: resultados.csv, summary.json (con el desbalance) y mosaico.png.

Uso: python app/merge.py <carpeta_salida> [--mosaico N]
"""
import argparse
import csv
import json
from pathlib import Path

from PIL import Image


def mosaico(carpeta_bordes, destino, maximo=16, lado=256):
    imagenes = sorted(carpeta_bordes.glob("*.png"))[:maximo]
    if not imagenes:
        return 0
    columnas = min(4, len(imagenes))
    filas = (len(imagenes) + columnas - 1) // columnas
    lienzo = Image.new("L", (columnas * lado, filas * lado), 0)
    for k, ruta in enumerate(imagenes):
        with Image.open(ruta) as im:
            im = im.convert("L")
            im.thumbnail((lado, lado))
            x = (k % columnas) * lado + (lado - im.width) // 2
            y = (k // columnas) * lado + (lado - im.height) // 2
            lienzo.paste(im, (x, y))
    lienzo.save(destino)
    return len(imagenes)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("salida", type=Path)
    ap.add_argument("--mosaico", type=int, default=16, help="imágenes de bordes en el mosaico")
    a = ap.parse_args()

    partes = sorted(a.salida.glob("part-*.json"))
    if not partes:
        raise SystemExit(f"no hay part-*.json en {a.salida}")
    pods = [json.loads(p.read_text(encoding="utf-8")) for p in partes]

    filas, encabezado = [], None
    for p in sorted(a.salida.glob("part-*.csv")):
        with open(p, newline="", encoding="utf-8") as fh:
            r = csv.reader(fh)
            encabezado = next(r)
            filas.extend(r)
    with open(a.salida / "resultados.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(encabezado)
        w.writerows(filas)

    t = [p["compute_seconds"] for p in pods]
    media = sum(t) / len(t)
    resumen = {
        "estrategia": pods[0]["estrategia"],
        "tareas": len(pods),
        "fotos": sum(p["fotos"] for p in pods),
        "errores": sum(p["errores"] for p in pods),
        "desbalance_I": round(max(t) / media, 4) if media > 0 else None,
        "computo_max_s": round(max(t), 4),
        "computo_medio_s": round(media, 4),
        "computo_total_s": round(sum(t), 4),
        "list_seconds_medio": round(sum(p["list_seconds"] for p in pods) / len(pods), 4),
        "primer_inicio": min(p["inicio"] for p in pods),
        "primer_inicio_computo": min(p["inicio_computo"] for p in pods),
        "ultimo_fin": max(p["fin"] for p in pods),
        "por_indice": [{k: p[k] for k in ("indice", "nodo", "fotos", "bytes", "list_seconds", "compute_seconds")}
                       for p in sorted(pods, key=lambda p: p["indice"])],
    }
    n_mosaico = mosaico(a.salida / "bordes", a.salida / "mosaico.png", a.mosaico)
    resumen["imagenes_en_mosaico"] = n_mosaico
    (a.salida / "summary.json").write_text(json.dumps(resumen, indent=2), encoding="utf-8")
    print(f"{resumen['fotos']} fotos de {len(pods)} tareas, {resumen['errores']} errores, "
          f"I = {resumen['desbalance_I']}, mosaico con {n_mosaico} imágenes")


if __name__ == "__main__":
    main()
