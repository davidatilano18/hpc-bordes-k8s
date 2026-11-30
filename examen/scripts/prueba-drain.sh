#!/usr/bin/env bash
# Defensa: drenar un worker a mitad de un Job. Lanza el Job completo (block, 16 tareas, 4 en paralelo),
# espera a que haya pods corriendo en el nodo elegido, lo drena y muestra que los índices que corrían ahí
# se vuelven a crear en otros nodos (podFailurePolicy: Ignore con DisruptionTarget) y que el Job termina.
# Al final reactiva el nodo (uncordon) y guarda la evidencia en examen/evidencias/drain/.
# Uso: bash examen/scripts/prueba-drain.sh [nodo]      (por defecto worker2)
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
NODO=${1:-worker2}
EV=examen/evidencias/drain; mkdir -p "$EV"
bash examen/scripts/correr-job.sh -e block -p 4 -t 16 -c drain -k > "$EV/job.log" 2>&1 &
TRABAJO=$!
JOB=bordes-drain
echo "Esperando pods corriendo en $NODO..."
until kubectl get pods -l "job=$JOB" --field-selector "spec.nodeName=$NODO,status.phase=Running" --no-headers 2>/dev/null | grep -q .; do sleep 2; done
kubectl get pods -l "job=$JOB" -o wide | tee "$EV/pods-antes.txt"
echo "== drenando $NODO"
kubectl drain "$NODO" --ignore-daemonsets --delete-emptydir-data --timeout=120s | tee "$EV/drain.txt"
kubectl get nodes | tee "$EV/nodos-durante.txt"
wait $TRABAJO || true
tail -3 "$EV/job.log"
kubectl get pods -l "job=$JOB" -o wide | tee "$EV/pods-despues.txt"
kubectl describe job "$JOB" | tee "$EV/describe-job.txt" | grep -E "Pods Statuses|Completed Indexes|Failed Indexes"
kubectl uncordon "$NODO"
kubectl delete job "$JOB" --wait=false >/dev/null
echo "Evidencia en $EV/"
