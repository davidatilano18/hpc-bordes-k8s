#!/usr/bin/env bash
# Parte 3: tiempo de arranque de un pod en un nodo SIN la imagen (primera corrida, tiene que descargarla
# de GHCR) contra uno que YA la tiene. Borra la imagen de los 3 nodos, corre un Job pequeño (3 tareas,
# 3 en paralelo, 60 fotos) dos veces y guarda los eventos de descarga y el arranque de cada pod.
# Resultado: examen/resultados/arranque-imagen.csv
# Uso: bash examen/scripts/medir-arranque.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
CSV=examen/resultados/arranque-imagen.csv
mkdir -p examen/resultados
echo "corrida,pod,nodo,creado,contenedor_inicia,arranque_pod_s,descarga_imagen" > "$CSV"
for n in "${NODOS[@]}"; do ssh_nodo "$n" "sudo k3s crictl rmi $IMAGEN >/dev/null 2>&1 || true"; done
for corrida in imagen-fria imagen-caliente; do
  bash examen/scripts/correr-job.sh -e block -p 3 -t 3 -n 60 -c "$corrida" -k | grep -E "T =|RESULTADO"
  job="bordes-$corrida"
  kubectl get pods -l "job=$job" -o jsonpath='{range .items[*]}{.metadata.name},{.spec.nodeName},{.metadata.creationTimestamp},{.status.containerStatuses[0].state.terminated.startedAt}{"\n"}{end}' |
  while IFS=, read -r pod nodo creado inicia; do
    s=$(( $(a_epoch "$inicia") - $(a_epoch "$creado") ))
    descarga=$(grep "$pod" "examen/salidas/$corrida/eventos-imagen.txt" | grep -oE "in [0-9.]+m?s \([0-9.]+m?s including waiting\)|already present on machine" | head -1)
    echo "$corrida,$pod,$nodo,$creado,$inicia,$s,${descarga:-?}" >> "$CSV"
  done
  kubectl delete job "$job" --wait=false >/dev/null
done
column -s, -t "$CSV" | cut -c1-160
