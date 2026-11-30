#!/usr/bin/env bash
# Lanza un Job indexado, espera a que termine, une resultados y reporta el tiempo de pared.
#
# Uso: bash scripts/correr-job.sh [opciones]
#   -e estrategia  block | cyclic | lpt            (por defecto block)
#   -p paralelo    pods simultáneos                 (4)
#   -t tareas      completions                      (16)
#   -n limite      usar solo las primeras N fotos   (0 = todas)
#   -g             guardar imágenes de bordes y mosaico
#   -f indice      provocar un fallo en ese índice en su primer intento
#   -c corrida     nombre de la corrida             (se genera solo)
#   -k             conservar el Job al terminar (para "kubectl describe job")
# Imprime al final una línea "RESULTADO;..." que usa el barrido.
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
cargar_dataset

ESTRATEGIA=block PARALELO=4 TAREAS=16 LIMITE=0 GUARDAR_BORDES=0 FALLAR_INDICE=-1 CORRIDA="" CONSERVAR=0
while getopts "e:p:t:n:gf:c:k" o; do
  case $o in
    e) ESTRATEGIA=$OPTARG ;; p) PARALELO=$OPTARG ;; t) TAREAS=$OPTARG ;; n) LIMITE=$OPTARG ;;
    g) GUARDAR_BORDES=1 ;; f) FALLAR_INDICE=$OPTARG ;; c) CORRIDA=$OPTARG ;; k) CONSERVAR=1 ;;
    *) sed -n '2,13p' "$0"; exit 2 ;;
  esac
done
CORRIDA=${CORRIDA:-${ESTRATEGIA}-p${PARALELO}-$(date +%H%M%S)}
JOB_NAME="bordes-$(echo "$CORRIDA" | tr '[:upper:]_' '[:lower:]-')"
export JOB_NAME TAREAS PARALELO ESTRATEGIA CARPETA CORRIDA LIMITE GUARDAR_BORDES FALLAR_INDICE
export CPU_REQUEST=${CPU_REQUEST:-500m} CPU_LIMIT=${CPU_LIMIT:-1}

SALIDA="datos/salida/$CORRIDA"
rm -rf "$SALIDA"; mkdir -p "$SALIDA"
kubectl delete job "$JOB_NAME" --ignore-not-found --wait=true >/dev/null
envsubst < k8s/job-indexado.yaml.tpl > "$SALIDA/job.yaml"
kubectl apply -f "$SALIDA/job.yaml" >/dev/null
echo "Job $JOB_NAME: $ESTRATEGIA, $TAREAS tareas, $PARALELO en paralelo, límite $LIMITE fotos"

# Espera a que el Job termine (Complete) o falle (Failed).
while true; do
  estado=$(kubectl get job "$JOB_NAME" -o jsonpath='{range .status.conditions[?(@.status=="True")]}{.type}{" "}{end}')
  [[ $estado == *Complete* || $estado == *Failed* ]] && break
  sleep 2
done
kubectl get pods -l "job=$JOB_NAME" -o wide --sort-by=.metadata.creationTimestamp > "$SALIDA/pods.txt"
kubectl get job "$JOB_NAME" -o yaml > "$SALIDA/job-status.yaml"

inicio=$(kubectl get job "$JOB_NAME" -o jsonpath='{.status.startTime}')
fin=$(kubectl get job "$JOB_NAME" -o jsonpath='{.status.completionTime}')
if [[ $estado != *Complete* ]]; then
  echo "El Job falló ($estado). Revisa: kubectl describe job $JOB_NAME" >&2
  exit 1
fi
T=$(( $(a_epoch "$fin") - $(a_epoch "$inicio") ))

"$PY" app/merge.py "$SALIDA" | sed 's/^/  merge: /'
read -r I LISTADO ARRANQUE NODOS < <("$PY" - "$SALIDA/summary.json" "$inicio" <<'PY'
import json, sys
from datetime import datetime
s = json.load(open(sys.argv[1], encoding="utf-8"))
inicio_job = datetime.fromisoformat(sys.argv[2].replace("Z", "+00:00")).timestamp()
nodos = len({p["nodo"] for p in s["por_indice"]})
print(s["desbalance_I"], s["list_seconds_medio"], round(s["primer_inicio_computo"] - inicio_job, 2), nodos)
PY
)
NODOS=$(printf '%s' "$NODOS" | tr -d '\r')   # en Windows, Python termina la linea con CR
echo "  T = $T s, I = $I, listado medio = $LISTADO s, arranque hasta el primer cómputo = $ARRANQUE s, nodos = $NODOS"
echo "RESULTADO;$CORRIDA;$ESTRATEGIA;$PARALELO;$TAREAS;$T;$I;$LISTADO;$ARRANQUE;$NODOS;$inicio;$fin"
[[ $CONSERVAR == 1 ]] || kubectl delete job "$JOB_NAME" --wait=false >/dev/null
