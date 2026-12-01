# Detección de bordes por lotes con Jobs indexados en Kubernetes

Proyecto HPC del equipo 7 (dataset **COCO 2017, validación: 5,000 fotos**).
Integrantes: David Israel Atilano Quiroz, Ricardo Leonel Ordaz Aguilar, Javier Yael Narváez Olguín y Daniela Sánchez García.

Un Job indexado de Kubernetes reparte el lote de fotos entre 16 tareas. Cada pod toma su parte, le aplica
**escala de grises → desenfoque gaussiano → filtro Sobel → umbral** y escribe sus tiempos. Después se mide
cuánto mejora el tiempo con 1, 2, 4 y 8 pods en paralelo y cómo cambia el desbalance según la estrategia de
reparto (`block`, `cyclic` y `lpt`).

```
datos/entrada (montada en /data de los 3 workers de kind)
        │
        ▼
Job indexado (completions: 16, parallelism: p) ──► pods 0..15: worker.py
        │                                               part-XXXX.csv / part-XXXX.json
        ▼
merge.py ──► resultados.csv, summary.json (desbalance I), mosaico.png
        │
        ▼
barrido.sh (36 corridas) ──► resultados/tiempos.csv ──► analyze.py ──► tabla y gráficas
```

## Estructura

| Ruta | Qué es |
|---|---|
| `app/worker.py` | Worker: elige sus fotos según índice y estrategia y aplica el pipeline de bordes. |
| `app/merge.py` | Une las partes en `resultados.csv` y `summary.json` y arma el mosaico. |
| `app/Dockerfile` | Imagen `bordes:1.0` (Python 3.12, numpy y Pillow). |
| `k8s/kind-config.yaml.tpl` | Clúster kind: 1 control-plane + 3 workers con `datos/` montada en `/data`. |
| `k8s/job-indexado.yaml.tpl` | Plantilla del Job indexado (comentada). |
| `scripts/descargar-datos.sh` | Descarga el dataset y escribe `datos/dataset.env`. |
| `scripts/probar-local.sh` | Fase 1: simula 4 índices en la terminal, sin Kubernetes. |
| `scripts/crear-cluster.sh` | Crea el clúster y carga la imagen. |
| `scripts/correr-job.sh` | Lanza un Job, espera, une resultados y reporta T(p). |
| `scripts/demo.sh` | Corrida de demostración: 8 tareas, 4 en paralelo, 400 fotos, con mosaico. |
| `scripts/prueba-fallo.sh` | Provoca un fallo en el índice 3 y guarda la evidencia del reintento. |
| `scripts/barrido.sh` | Las 36 corridas del experimento → `resultados/tiempos.csv`. |
| `scripts/analyze.py` | Speedup, eficiencia, fracción serial, desbalance y gráficas. |
| `resultados/` | Resultados versionados: tiempos, tabla, gráficas, mosaico y evidencias. |

## Requisitos

Docker Desktop o Docker Engine ≥ 24 (con al menos 4 CPU y 6 GB asignados), kind ≥ 0.23, kubectl ≥ 1.33,
Python ≥ 3.10 y `envsubst`, `curl`, `unzip`. En Windows funciona desde Git Bash o WSL 2.
Se necesita Kubernetes ≥ 1.33 por `backoffLimitPerIndex`; kind 0.29 usa 1.33 por defecto.

## Reproducir desde cero

```bash
git clone <este repositorio> && cd hpc-bordes-k8s
python -m venv .venv && .venv/bin/pip install numpy pillow matplotlib   # en Windows: .venv/Scripts/pip

bash scripts/descargar-datos.sh coco      # ~780 MB; deja las fotos en datos/entrada/val2017
bash scripts/probar-local.sh block 200    # fase 1: prueba local con 4 índices
docker build -t bordes:1.0 app            # imagen del worker
bash scripts/crear-cluster.sh             # clúster kind + carga de la imagen
bash scripts/preparar-demo.sh             # antes de presentar: enciende y revisa todo
bash scripts/demo.sh                      # fase 2: Job de demostración y mosaico
bash scripts/prueba-fallo.sh              # tolerancia a fallos con backoffLimitPerIndex
bash scripts/barrido.sh                   # fase 3: 36 corridas (tarda alrededor de una hora)
.venv/bin/python scripts/analyze.py       # fase 4: tabla de S(p), E(p), f e I y gráficas
```

Para borrar el clúster: `kind delete cluster --name bordes`.

## Métricas

- Tiempo de pared del Job: `T(p) = completionTime − startTime`.
- Speedup `S(p) = T(1) / T(p)` y eficiencia `E(p) = S(p) / p`.
- Fracción serial (Amdahl): `f = (1/S(p) − 1/p) / (1 − 1/p)`.
- Desbalance `I = max(tᵢ) / media(tᵢ)` con el tiempo de cómputo de cada tarea; `I = 1` es un reparto perfecto.

## Estrategias de reparto

- **block**: bloques contiguos de la lista ordenada de fotos.
- **cyclic**: la foto *i* va a la tarea *i* mod 16.
- **lpt**: fotos de mayor a menor tamaño de archivo; cada una a la tarea con menos carga acumulada.

## Resultados (COCO 2017, 5,000 fotos, 16 tareas, promedio de 3 repeticiones)

Laptop con Windows 11, 12 núcleos lógicos y Docker Desktop (8 GB); kind 0.29 con Kubernetes 1.33.1.

| Estrategia | T(1) [s] | T(8) [s] | S(8) | E(8) | f (p = 8) | I (p = 8) |
|---|---|---|---|---|---|---|
| block | 229.0 | 41.3 | 5.54 | 0.69 | 0.063 | 1.172 |
| cyclic | 212.0 | 36.0 | 5.89 | 0.74 | 0.051 | 1.042 |
| lpt | 209.7 | 36.7 | 5.72 | 0.71 | 0.057 | 1.025 |

Tabla completa en `resultados/tabla_rendimiento.md`; gráficas en `resultados/speedup.png`, `eficiencia.png`,
`desbalance.png` y `costo_por_foto.png`; mosaico de la demostración en `resultados/mosaico.png`; evidencia del
reintento por índice en `resultados/prueba-fallo/`. El reporte técnico (LaTeX) está en `reporte/`.

## Probado en otra máquina

- **Probado por:** Ricardo Leonel Ordaz Aguilar
- **Sistema operativo:** Microsoft Windows 11 Home Single Language 10.0.26300 (Git Bash, Python 3.14.2)
- **Procesador:** 12th Gen Intel(R) Core(TM) i5-12450HX, 8 núcleos / 12 hilos
- **RAM:** 16 GB (15.7 GB utilizables)
- **Fotos procesadas:** 200 (`bash scripts/probar-local.sh block 200`, 4 tareas de 50 fotos, 0 errores)
- **Tiempos de cómputo** (salida del script):

```
[0/4] block: 50 fotos, 0 errores, listado 0.10 s, cómputo 1.09 s, nodo Lenovo_de_Lio
[1/4] block: 50 fotos, 0 errores, listado 0.10 s, cómputo 1.05 s, nodo Lenovo_de_Lio
[2/4] block: 50 fotos, 0 errores, listado 0.08 s, cómputo 1.05 s, nodo Lenovo_de_Lio
[3/4] block: 50 fotos, 0 errores, listado 0.09 s, cómputo 1.07 s, nodo Lenovo_de_Lio
200 fotos de 4 tareas, 0 errores, I = 1.0225, mosaico con 16 imágenes
```

- **Mosaico correcto:** sí. Las 16 imágenes muestran bordes blancos nítidos sobre fondo negro y se reconocen las escenas.
