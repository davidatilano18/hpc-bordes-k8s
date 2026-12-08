# Examen HPC: detección de bordes en un clúster real (Ruta B, nube: DigitalOcean)

Mismo proyecto que la raíz del repositorio (equipo 7, COCO 2017 val, 5,000 fotos), pero en un clúster k3s de
**tres máquinas virtuales (droplets) en DigitalOcean** en lugar de kind dentro de una laptop. El código de `app/` no
cambia; cambia la infraestructura: red real entre nodos, imagen en un registro público y almacenamiento compartido
por NFS.

Pregunta central: **¿qué cambia en el rendimiento cuando los pods corren en máquinas distintas de verdad?**
La línea base es `resultados/tiempos.csv` (36 corridas en kind).

> **Por qué DigitalOcean y no Azure.** El plan original era Azure (los scripts siguen en `azure/`). El 8 de
> diciembre de 2026 Azure rechazó las tres vías: Azure for Students y la prueba gratuita ("You're not eligible for
> an Azure free account") y, con pago por uso, todos los tamaños de VM salieron `SkuNotAvailable` en 19 regiones
> para la suscripción nueva. No se llegó a crear ninguna VM (costo 0). DigitalOcean, que también está en el
> GitHub Student Developer Pack, sí permitió crear los droplets.

## Máquinas usadas

| Nodo | Papel | Droplet | CPU | RAM | Sistema | IP privada (VPC) |
|---|---|---|---|---|---|---|
| `lider` | k3s servidor (control-plane) + servidor NFS; también corre pods | `s-2vcpu-4gb`, nyc1 | 2 vCPU DO-Regular @ 2.0 GHz | 4 GB | Ubuntu 24.04.5 LTS, kernel 6.8 | 10.116.0.2 |
| `worker1` | k3s agente + cliente NFS | `s-2vcpu-4gb`, nyc1 | 2 vCPU DO-Regular @ 2.0 GHz | 4 GB | Ubuntu 24.04.5 LTS | 10.116.0.3 |
| `worker2` | k3s agente + cliente NFS | `s-2vcpu-4gb`, nyc1 | 2 vCPU DO-Regular @ 2.0 GHz | 4 GB | Ubuntu 24.04.5 LTS | 10.116.0.4 |

Total: **6 vCPU y 12 GB** en tres máquinas distintas. k3s v1.37.3+k3s1, containerd 2.3.7. Salidas completas en
`evidencias/maquinas.txt` y `evidencias/get-nodes.txt`.

## Red

```
                 DigitalOcean, región nyc1, VPC por defecto 10.116.0.0/20
  ┌──────────────────────────────┐   ┌──────────────────────┐   ┌──────────────────────┐
  │ lider    10.116.0.2          │   │ worker1  10.116.0.3  │   │ worker2  10.116.0.4  │
  │ k3s servidor (+ pods)        │   │ k3s agente           │   │ k3s agente           │
  │ NFS /srv/datos               │◄──┤ cliente NFS          │   │ cliente NFS          │
  │   entrada/val2017 (5000 fotos)│   └──────────────────────┘   └──────────────────────┘
  │   salida/<corrida>           │◄── eth1 (VPC): NFS 2049, k3s 6443, kubelet 10250, Flannel VXLAN 8472/UDP
  └──────────────┬───────────────┘
                 │ eth0 (pública): solo 22 y 6443, y solo desde la IP de la laptop que administra
            laptop (kubectl, scripts)            Imagen: ghcr.io/davidatilano18/bordes:1.0 (amd64 + arm64)
```

Cada droplet tiene dos tarjetas: `eth0` con IP pública y `eth1` en la VPC. k3s se instala con
`--node-ip <IP privada>` y `--flannel-iface eth1`, así que **todo el tráfico entre nodos y el NFS van por la red
privada**. Un firewall de nube (`hpc-bordes-fw`, por etiqueta) deja libre el tráfico entre los droplets y desde
internet solo abre SSH y la API de Kubernetes para la IP de la laptop.

| Pieza | Cómo se resuelve |
|---|---|
| Clúster | k3s: `lider` en modo servidor (también es nodo de cómputo) y `worker1`, `worker2` como agentes unidos con el token. |
| Almacenamiento | NFS servido desde el líder (`/srv/datos`), PV `datos-nfs` con `ReadWriteMany` y PVC `datos` montado en `/data` de cada pod. |
| Imagen | `bordes:1.0` en GHCR para `linux/amd64` y `linux/arm64`, paquete público (se descarga sin credenciales). |
| Job | El Job indexado del proyecto con la imagen de GHCR, el PVC en lugar de `hostPath`, `topologySpreadConstraints` para repartir los pods entre nodos y `podFailurePolicy` (un pod desalojado por drenar su nodo no cuenta como fallo). |

## Pasos para reproducirlo

Requisitos en la laptop: token de la API de DigitalOcean en `~/.do-token`, `kubectl`, `ssh`, Docker con `buildx`,
`gh` y Python con matplotlib. En Windows, todo desde Git Bash. No hace falta instalar `doctl`: los scripts usan la
API REST con `curl`.

```bash
bash examen/digitalocean/crear-vms.sh          # 3 droplets Ubuntu 24.04 + firewall; IPs en digitalocean/nodos.env
bash examen/digitalocean/montar-cluster-do.sh  # k3s + NFS + COCO descargado en el NFS + kubeconfig local
export KUBECONFIG=examen/kubeconfig
bash examen/scripts/publicar-imagen.sh         # imagen multiplataforma en GHCR, pública
bash examen/scripts/preparar-volumen.sh        # PV/PVC NFS (queda Bound)
bash examen/scripts/medir-arranque.sh          # arranque con y sin la imagen en el nodo
bash examen/scripts/demo.sh                    # 8 tareas, 4 en paralelo, 400 fotos, mosaico
bash examen/scripts/prueba-drain.sh worker2    # drena un worker a mitad del Job; el Job termina
bash examen/scripts/barrido.sh                 # block y lpt × p = 1, 2, 4, 6, 8 × 3 repeticiones
python examen/scripts/comparar.py              # kind vs. clúster real: T(p), S(p), E(p), fotos/s, cuello de botella
bash examen/digitalocean/borrar-todo.sh        # al terminar: borra droplets y firewall y deja evidencia
```

Alternativas incluidas: `azure/` (mismo flujo con Azure CLI) y `local/` (3 VMs de VirtualBox con Vagrant en una
sola laptop, red privada 192.168.56.0/24, `vagrant up` y luego `local/montar-cluster-local.sh`). Los scripts de
`scripts/` detectan solos en qué modo están (`digitalocean/nodos.env`, `local/ssh-config` o Azure).

## Defensa en vivo

```bash
export KUBECONFIG=examen/kubeconfig
kubectl get nodes -o wide
bash examen/scripts/correr-job.sh -e lpt -p <el que pida el docente> -t 16 -k
kubectl get pods -o wide                       # en qué nodo corre cada índice
bash examen/scripts/prueba-drain.sh worker2    # drena un worker a mitad del Job; el Job termina
```

Al drenar, los pods del nodo reciben la condición `DisruptionTarget`; por la `podFailurePolicy` el controlador no lo
cuenta como fallo y crea otro pod **con el mismo índice** en un nodo disponible, que vuelve a procesar solo las fotos
de ese índice. Los índices ya terminados no se repiten. En la prueba guardada (`evidencias/drain/`) se drenó
`worker2` a mitad de un Job de 16 tareas: terminó con `16 Succeeded / 0 Failed` y los índices de `worker2` se
reprogramaron en `lider` y `worker1`.

## Entregables en esta carpeta

| Ruta | Contenido |
|---|---|
| `digitalocean/` | Creación de droplets y firewall, montaje del clúster y borrado (ruta usada). |
| `azure/`, `local/` | Las mismas piezas para Azure y para 3 VMs locales con Vagrant (alternativas). |
| `instalar/` | `lider.sh` (k3s servidor + NFS) y `worker.sh` (cliente NFS, prueba de montaje a mano y unión al clúster). |
| `k8s/` | PV/PVC NFS y plantilla del Job para el clúster, comentados. |
| `scripts/` | Demo, barrido, medición de arranque, prueba de drenado y comparación con kind. |
| `resultados/` | `tiempos-cluster.csv`, gráfica comparativa, arranque con y sin imagen, salidas por corrida. |
| `evidencias/` | Salidas de terminal: nodos Ready, NFS montado a mano, PVC Bound, imagen en GHCR, pods por nodo, drain y limpieza. |
| `reporte/` | Reporte de análisis (máx. 4 páginas) en LaTeX y PDF. |
