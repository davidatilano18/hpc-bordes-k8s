"""Worker del Job indexado: detección de bordes sobre la parte del lote que le toca.

Cada pod recibe su índice (JOB_COMPLETION_INDEX, lo pone Kubernetes) y el total de tareas,
lista las fotos en el mismo orden que los demás pods, elige las suyas según la estrategia
de reparto y les aplica: escala de grises -> desenfoque gaussiano -> filtro Sobel -> umbral.

Escribe en la carpeta de salida:
  part-XXXX.csv   una fila por foto (tamaño, megapíxeles, milisegundos, proporción de bordes)
  part-XXXX.json  tiempos del pod (listado, cómputo, inicio y fin) y nodo donde corrió
  bordes/         imágenes de bordes reducidas, solo si --guardar-bordes

Uso local (simulando el índice 0 de 4 tareas):
  python app/worker.py --indice 0 --tareas 4 --entrada datos/entrada/val2017 --salida datos/salida/prueba
"""
import argparse
import csv
import heapq
import json
import os
import socket
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

EXTENSIONES = {".jpg", ".jpeg", ".png"}
UMBRAL = 25.0            # magnitud del gradiente (0-255) a partir de la cual un píxel es borde
RADIO_GAUSS = 1.5        # radio del desenfoque gaussiano, en píxeles
LADO_MINIATURA = 256     # lado máximo de las imágenes de bordes que se guardan para el mosaico


# ----------------------------------------------------------------------------------------
# Reparto de fotos entre tareas
# ----------------------------------------------------------------------------------------
def listar_fotos(entrada, limite=0):
    """Lista las fotos en orden alfabético (el mismo orden en todos los pods)."""
    fotos = []
    for raiz, _, archivos in os.walk(entrada):
        for nombre in archivos:
            if Path(nombre).suffix.lower() in EXTENSIONES:
                ruta = os.path.join(raiz, nombre)
                fotos.append((os.path.relpath(ruta, entrada).replace(os.sep, "/"), os.path.getsize(ruta)))
    fotos.sort()
    return fotos[:limite] if limite > 0 else fotos


def repartir(fotos, indice, tareas, estrategia):
    """Devuelve las fotos (nombre, bytes) que le tocan a la tarea `indice`."""
    n = len(fotos)
    if estrategia == "block":
        # Bloques contiguos de la lista ordenada; los primeros n % tareas bloques llevan una foto más.
        base, resto = divmod(n, tareas)
        inicio = indice * base + min(indice, resto)
        fin = inicio + base + (1 if indice < resto else 0)
        return fotos[inicio:fin]
    if estrategia == "cyclic":
        # La foto i va a la tarea i mod tareas.
        return fotos[indice::tareas]
    if estrategia == "lpt":
        # Longest Processing Time: de mayor a menor tamaño de archivo, cada foto a la tarea con
        # menos carga acumulada. Todos los pods calculan el mismo reparto (es determinista).
        cargas = [(0, t) for t in range(tareas)]
        heapq.heapify(cargas)
        mias = []
        for nombre, tam in sorted(fotos, key=lambda f: (-f[1], f[0])):
            carga, tarea = heapq.heappop(cargas)
            if tarea == indice:
                mias.append((nombre, tam))
            heapq.heappush(cargas, (carga + tam, tarea))
        return mias
    raise ValueError(f"estrategia desconocida: {estrategia}")


# ----------------------------------------------------------------------------------------
# Pipeline de bordes
# ----------------------------------------------------------------------------------------
def detectar_bordes(ruta):
    """Gris -> desenfoque gaussiano -> Sobel -> umbral. Devuelve (máscara, ancho, alto)."""
    with Image.open(ruta) as im:
        ancho, alto = im.size
        gris = im.convert("L").filter(ImageFilter.GaussianBlur(RADIO_GAUSS))
    g = np.asarray(gris, dtype=np.float32)
    # Sobel con desplazamientos de la imagen (equivale a convolucionar con los kernels 3x3).
    p = np.pad(g, 1, mode="edge")
    gx = (p[:-2, 2:] + 2 * p[1:-1, 2:] + p[2:, 2:]) - (p[:-2, :-2] + 2 * p[1:-1, :-2] + p[2:, :-2])
    gy = (p[2:, :-2] + 2 * p[2:, 1:-1] + p[2:, 2:]) - (p[:-2, :-2] + 2 * p[:-2, 1:-1] + p[:-2, 2:])
    magnitud = np.hypot(gx, gy) / 4.0          # la respuesta máxima de Sobel es 4*255 por eje
    return magnitud > UMBRAL, ancho, alto


def guardar_miniatura(mascara, destino):
    im = Image.fromarray((mascara * 255).astype(np.uint8))
    # Engrosa los bordes antes de reducir para que no se pierdan en la miniatura.
    im = im.filter(ImageFilter.MaxFilter(3))
    im.thumbnail((LADO_MINIATURA, LADO_MINIATURA))
    destino.parent.mkdir(parents=True, exist_ok=True)
    im.save(destino)


# ----------------------------------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--indice", type=int, default=int(os.getenv("JOB_COMPLETION_INDEX", "0")))
    ap.add_argument("--tareas", type=int, default=int(os.getenv("TOTAL_TAREAS", "1")))
    ap.add_argument("--estrategia", default=os.getenv("ESTRATEGIA", "block"), choices=["block", "cyclic", "lpt"])
    ap.add_argument("--entrada", default=os.getenv("ENTRADA", "/data/entrada"))
    ap.add_argument("--salida", default=os.getenv("SALIDA", "/data/salida"))
    ap.add_argument("--limite", type=int, default=int(os.getenv("LIMITE", "0")),
                    help="usar solo las primeras N fotos (0 = todas)")
    ap.add_argument("--guardar-bordes", action="store_true", default=os.getenv("GUARDAR_BORDES", "0") == "1")
    ap.add_argument("--fallar-indice", type=int, default=int(os.getenv("FALLAR_INDICE", "-1")),
                    help="prueba de tolerancia a fallos: este índice sale con código 1 en su primer intento")
    a = ap.parse_args()

    salida = Path(a.salida)
    salida.mkdir(parents=True, exist_ok=True)
    nodo = os.getenv("NODE_NAME", socket.gethostname())

    # Prueba de fallos: el primer intento del índice elegido deja una marca y falla a propósito.
    if a.indice == a.fallar_indice:
        marca = salida / f"fallo-{a.indice:04d}.marca"
        if not marca.exists():
            marca.write_text(f"primer intento fallido en {nodo}\n")
            print(f"[{a.indice}] fallo provocado en el primer intento", flush=True)
            sys.exit(1)

    inicio = time.time()
    t0 = time.perf_counter()
    fotos = listar_fotos(a.entrada, a.limite)
    list_seconds = time.perf_counter() - t0
    mias = repartir(fotos, a.indice, a.tareas, a.estrategia)

    filas, errores = [], 0
    t1 = time.perf_counter()
    for nombre, tam in mias:
        ta = time.perf_counter()
        try:
            mascara, ancho, alto = detectar_bordes(os.path.join(a.entrada, nombre))
            ms = (time.perf_counter() - ta) * 1000
            filas.append([a.indice, nombre, tam, ancho, alto, round(ancho * alto / 1e6, 4),
                          round(ms, 3), round(float(mascara.mean()), 5), ""])
            if a.guardar_bordes:
                guardar_miniatura(mascara, salida / "bordes" / (Path(nombre).stem + ".png"))
        except Exception as e:  # una foto dañada no detiene al pod
            errores += 1
            filas.append([a.indice, nombre, tam, "", "", "", "", "", f"{type(e).__name__}: {e}"])
    compute_seconds = time.perf_counter() - t1

    with open(salida / f"part-{a.indice:04d}.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["indice", "archivo", "bytes", "ancho", "alto", "megapixeles", "ms", "prop_bordes", "error"])
        w.writerows(filas)
    resumen = {
        "indice": a.indice, "tareas": a.tareas, "estrategia": a.estrategia, "nodo": nodo,
        "pod": os.getenv("POD_NAME", socket.gethostname()),
        "fotos": len(mias), "bytes": sum(t for _, t in mias), "errores": errores,
        "list_seconds": round(list_seconds, 4), "compute_seconds": round(compute_seconds, 4),
        "inicio": inicio, "inicio_computo": inicio + list_seconds, "fin": time.time(),
    }
    (salida / f"part-{a.indice:04d}.json").write_text(json.dumps(resumen, indent=2), encoding="utf-8")
    print(f"[{a.indice}/{a.tareas}] {a.estrategia}: {len(mias)} fotos, {errores} errores, "
          f"listado {list_seconds:.2f} s, cómputo {compute_seconds:.2f} s, nodo {nodo}", flush=True)


if __name__ == "__main__":
    main()
