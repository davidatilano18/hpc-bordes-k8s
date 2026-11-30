# Examen HPC: detección de bordes en un clúster real (Ruta B, nube)

Mismo proyecto que la raíz del repositorio (equipo 7, COCO 2017, 5,000 fotos), pero en un clúster k3s de
**tres máquinas virtuales en Azure** en lugar de kind dentro de una laptop. El código de `app/` no cambia; cambia
la infraestructura: red real entre nodos, imagen en un registro público y almacenamiento compartido por NFS.

Pregunta central: **¿qué cambia en el rendimiento cuando los pods corren en máquinas distintas de verdad?**
La línea base es `resultados/tiempos.csv` (36 corridas en kind).

## Arquitectura

```
                      Azure, red virtual 10.20.0.0/16, subred 10.20.1.0/24
  ┌──────────────────────────────┐   ┌──────────────────────┐   ┌──────────────────────┐
  │ lider   (Standard_B2s)       │   │ worker1 (B2s)        │   │ worker2 (B2s)        │
  │ k3s servidor + también corre │   │ k3s agente           │   │ k3s agente           │
  │ pods; NFS: /srv/datos        │◄──┤ cliente NFS          │   │ cliente NFS          │
  │   entrada/val2017 (fotos)    │   └──────────────────────┘   └──────────────────────┘
  │   salida/<corrida>           │◄──────────── NFS 2049 / k3s 6443, 10250, 8472 (red privada)
  └──────────────┬───────────────┘
                 │ 22 y 6443 abiertos solo para la IP de la laptop que administra
            laptop (kubectl, scripts)            Imagen: ghcr.io/davidatilano18/bordes:1.0 (amd64 + arm64)
```

Las IPs reales y los recursos de cada VM se guardan en `evidencias/` al montar el clúster.

| Pieza | Cómo se resuelve |
|---|---|
| Clúster | k3s: `lider` en modo servidor (también es nodo de cómputo) y `worker1`, `worker2` como agentes. |
| Almacenamiento | NFS servido desde el líder (`/srv/datos`), PV con `ReadWriteMany` y PVC `datos` montado en `/data`. |
| Imagen | `bordes:1.0` publicada en GHCR para `linux/amd64` y `linux/arm64`, paquete público. |
| Job | El mismo Job indexado del proyecto con la imagen de GHCR, el PVC en lugar de `hostPath`, `topologySpreadConstraints` y `podFailurePolicy` (un pod desalojado por drenar su nodo no cuenta como fallo). |

## Pasos para reproducirlo

Requisitos en la laptop: Azure CLI con una suscripción (Azure for Students), `kubectl`, `ssh`, Docker con `buildx`,
`gh` y Python con matplotlib. En Windows, todo desde Git Bash.

```bash
az login
bash examen/azure/crear-vms.sh               # 3 VMs Ubuntu 24.04 en la misma red privada
bash examen/instalar/montar-cluster.sh coco  # k3s + NFS + dataset en el NFS + kubeconfig local
export KUBECONFIG=examen/kubeconfig
bash examen/scripts/publicar-imagen.sh       # imagen multiplataforma en GHCR, pública
bash examen/scripts/preparar-volumen.sh      # PV/PVC NFS (queda Bound)
bash examen/scripts/demo.sh                  # 8 tareas, 4 en paralelo, 400 fotos, mosaico
bash examen/scripts/medir-arranque.sh        # arranque con y sin la imagen en el nodo
bash examen/scripts/barrido.sh               # block y lpt × p = 1, 2, 4, 6, 8 × 3 repeticiones
python examen/scripts/comparar.py            # kind vs. clúster real, fotos/s y cuello de botella
bash examen/azure/energia.sh apagar          # entre sesiones: las VMs apagadas no cobran cómputo
bash examen/azure/borrar-todo.sh             # al terminar: borra todo y deja evidencia
```

Ruta A (laptops del equipo con Ubuntu): `instalar/lider.sh` y `instalar/worker.sh` se corren igual en cada laptop
(con la red local, p. ej. `sudo bash lider.sh 192.168.1.0/24`); el resto de los scripts no cambia.

## Defensa en vivo

```bash
kubectl get nodes -o wide
bash examen/scripts/correr-job.sh -e lpt -p <el que pida el docente> -t 16 -k
kubectl get pods -o wide                     # en qué nodo corre cada índice
bash examen/scripts/prueba-drain.sh worker2  # drena un worker a mitad del Job; el Job termina
```

Al drenar, los pods del nodo reciben la condición `DisruptionTarget`; por la `podFailurePolicy` el controlador
no lo cuenta como fallo y crea otro pod **con el mismo índice** en un nodo disponible, que vuelve a procesar
solo las fotos de ese índice. Los índices ya terminados no se repiten.

## Entregables en esta carpeta

| Ruta | Contenido |
|---|---|
| `azure/`, `instalar/` | Scripts de creación de VMs, instalación de k3s y NFS, encendido/apagado y borrado. |
| `k8s/` | PV/PVC NFS y plantilla del Job para el clúster, comentados. |
| `scripts/` | Demo, barrido, medición de arranque, prueba de drenado y comparación con kind. |
| `resultados/` | `tiempos-cluster.csv`, gráfica comparativa, desglose por tarea y cuello de botella. |
| `evidencias/` | Salidas de terminal: nodos Ready, NFS montado, PVC Bound, pods por nodo, drain y limpieza. |
