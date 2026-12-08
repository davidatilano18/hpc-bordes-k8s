#!/usr/bin/env bash
# Parte 4: separa los posibles cuellos de botella del clúster real con tres mediciones pequeñas.
#   1. Red: latencia (ping) entre los nodos por la red privada.
#   2. Almacenamiento: leer las 312 fotos de una tarea (1/16 del dataset) por NFS desde worker1 contra leerlas
#      del disco local del líder, con la caché de páginas vacía en ambos casos.
#   3. CPU: el mismo cálculo de Python en un solo núcleo en el líder y en la laptop (línea base de kind).
# Correr con el clúster sin Jobs activos. Escribe examen/resultados/red-nfs-cpu.txt
# Uso: bash examen/scripts/medir-red-nfs.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
cargar_dataset
OUT=examen/resultados/red-nfs-cpu.txt
LIDER=$(ip_privada lider)
LISTA="ls /srv/datos/$CARPETA | head -312"
BENCH='import time; t=time.perf_counter(); s=0
for i in range(6_000_000): s += i*i % 7
print(round(time.perf_counter()-t, 2))'
{
  echo "== 1. Latencia por la red privada (ping, 20 paquetes)"
  for w in worker1 worker2; do
    echo "$w -> lider ($LIDER): $(ssh_nodo "$w" "ping -c 20 -i 0.2 -q $LIDER | tail -1")"
  done

  echo; echo "== 2. Leer 312 fotos (1 tarea), caché vacía"
  ssh_nodo worker1 "mkdir -p /mnt/prueba-nfs && (mountpoint -q /mnt/prueba-nfs || mount -t nfs $LIDER:/srv/datos /mnt/prueba-nfs)"
  ssh_nodo worker1 "sync; echo 3 > /proc/sys/vm/drop_caches; cd /mnt/prueba-nfs/$CARPETA && \
    /usr/bin/time -f 'NFS desde worker1: %e s' sh -c 'for f in \$(ls | head -312); do cat \$f > /dev/null; done' 2>&1; \
    du -ch \$(ls | head -312) | tail -1"
  ssh_nodo lider "sync; echo 3 > /proc/sys/vm/drop_caches; cd /srv/datos/$CARPETA && \
    /usr/bin/time -f 'Disco local del lider: %e s' sh -c 'for f in \$(ls | head -312); do cat \$f > /dev/null; done' 2>&1"
  ssh_nodo worker1 "umount /mnt/prueba-nfs"

  echo; echo "== 3. CPU de un núcleo (mismo bucle de Python, segundos; menos es mejor)"
  echo "lider (droplet 2.0 GHz): $(ssh_nodo lider "python3 -c '$BENCH'")"
  echo "laptop (i5-13420H, donde corrió kind): $("$PY" -c "$BENCH")"
} | tr -d '\r' | tee "$OUT"
