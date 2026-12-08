#!/usr/bin/env bash
# Lanza un Job indexado en el clúster real, espera a que termine, une resultados en el líder (donde vive el
# NFS) y reporta T(p). Mismas opciones que scripts/correr-job.sh del proyecto en kind:
#   -e estrategia (block|cyclic|lpt)  -p paralelo  -t tareas  -n limite  -g (guardar bordes)
#   -f indice (fallo provocado)  -c corrida  -k (conservar el Job)
# Mientras corre, guarda cada 5 s el uso de CPU y memoria de los nodos (kubectl top nodes).
# Deja copia local en examen/salidas/<corrida>/ e imprime una línea "RESULTADO;...".
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
cargar_dataset

ESTRATEGIA=block PARALELO=4 TAREAS=16 LIMITE=0 GUARDAR_BORDES=0 FALLAR_INDICE=-1 CORRIDA="" CONSERVAR=0
while getopts "e:p:t:n:gf:c:k" o; do
  case $o in
    e) ESTRATEGIA=$OPTARG ;; p) PARALELO=$OPTARG ;; t) TAREAS=$OPTARG ;; n) LIMITE=$OPTARG ;;
    g) GUARDAR_BORDES=1 ;; f) FALLAR_INDICE=$OPTARG ;; c) CORRIDA=$OPTARG ;; k) CONSERVAR=1 ;;
    *) sed -n '2,8p' "$0"; exit 2 ;;
  esac
done
CORRIDA=${CORRIDA:-${ESTRATEGIA}-p${PARALELO}-$(date +%H%M%S)}
JOB_NAME="bordes-$(echo "$CORRIDA" | tr '[:upper:]_' '[:lower:]-')"
export JOB_NAME TAREAS PARALELO ESTRATEGIA CARPETA CORRIDA LIMITE GUARDAR_BORDES FALLAR_INDICE IMAGEN
export CPU_REQUEST=${CPU_REQUEST:-500m} CPU_LIMIT=${CPU_LIMIT:-1}

LOCAL="examen/salidas/$CORRIDA"
rm -rf "$LOCAL"; mkdir -p "$LOCAL"
ssh_nodo lider "sudo rm -rf /srv/datos/salida/$CORRIDA"
kubectl delete job "$JOB_NAME" --ignore-not-found --wait=true >/dev/null
envsubst < examen/k8s/job-cluster.yaml.tpl > "$LOCAL/job.yaml"
kubectl apply -f "$LOCAL/job.yaml" >/dev/null
echo "Job $JOB_NAME: $ESTRATEGIA, $TAREAS tareas, $PARALELO en paralelo, límite $LIMITE fotos, imagen $IMAGEN"

# Muestreo de recursos en segundo plano (metrics-server viene incluido en k3s).
( while true; do kubectl top nodes --no-headers 2>/dev/null | sed "s/^/$(date +%s) /"; sleep 5; done ) > "$LOCAL/recursos.txt" &
MUESTREO=$!
trap 'kill $MUESTREO 2>/dev/null || true' EXIT

while true; do
  # La API está en otra región: un corte momentáneo de red no debe abortar la espera.
  estado=$(kubectl get job "$JOB_NAME" -o jsonpath='{range .status.conditions[?(@.status=="True")]}{.type}{" "}{end}' 2>/dev/null || true)
  [[ $estado == *Complete* || $estado == *Failed* ]] && break
  sleep 2
done
kill $MUESTREO 2>/dev/null || true
kubectl get pods -l "job=$JOB_NAME" -o wide --sort-by=.metadata.creationTimestamp > "$LOCAL/pods.txt"
kubectl get events --field-selector involvedObject.kind=Pod --sort-by=.lastTimestamp 2>/dev/null \
  | grep -E "$JOB_NAME" | grep -E "Pull|already present" > "$LOCAL/eventos-imagen.txt" || true
kubectl get job "$JOB_NAME" -o yaml > "$LOCAL/job-status.yaml"

inicio=$(kubectl get job "$JOB_NAME" -o jsonpath='{.status.startTime}')
fin=$(kubectl get job "$JOB_NAME" -o jsonpath='{.status.completionTime}')
if [[ $estado != *Complete* ]]; then echo "El Job falló ($estado): kubectl describe job $JOB_NAME" >&2; exit 1; fi
T=$(( $(a_epoch "$fin") - $(a_epoch "$inicio") ))

# merge.py corre en el líder, junto a los datos; se traen el resumen y, si hay, el mosaico.
scp_a lider app/merge.py /tmp/merge.py
ssh_nodo lider "python3 /tmp/merge.py /srv/datos/salida/$CORRIDA" | sed 's/^/  merge: /'
for f in summary.json resultados.csv mosaico.png; do
  scp -q -i "$LLAVE" "$USUARIO@$(ip_publica lider):/srv/datos/salida/$CORRIDA/$f" "$LOCAL/" 2>/dev/null || true
done

read -r I LISTADO ARRANQUE NODOS < <("$PY" - "$LOCAL/summary.json" "$inicio" <<'PY'
import json, sys
from datetime import datetime
s = json.load(open(sys.argv[1], encoding="utf-8"))
inicio_job = datetime.fromisoformat(sys.argv[2].replace("Z", "+00:00")).timestamp()
print(s["desbalance_I"], s["list_seconds_medio"], round(s["primer_inicio_computo"] - inicio_job, 2),
      len({p["nodo"] for p in s["por_indice"]}))
PY
)
NODOS=$(printf '%s' "$NODOS" | tr -d '\r')
echo "  T = $T s, I = $I, listado medio = $LISTADO s, arranque = $ARRANQUE s, nodos = $NODOS"
echo "RESULTADO;$CORRIDA;$ESTRATEGIA;$PARALELO;$TAREAS;$T;$I;$LISTADO;$ARRANQUE;$NODOS;$inicio;$fin"
[[ $CONSERVAR == 1 ]] || kubectl delete job "$JOB_NAME" --wait=false >/dev/null
