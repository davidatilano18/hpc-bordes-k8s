#!/usr/bin/env bash
# Tolerancia a fallos: el índice 3 sale con código 1 en su primer intento.
# Con backoffLimitPerIndex: 1, Kubernetes reintenta solo ese índice y el Job termina bien.
# Guarda la evidencia en resultados/prueba-fallo/.
# Uso: bash scripts/prueba-fallo.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
bash scripts/correr-job.sh -e block -p 4 -t 8 -n 400 -f 3 -c fallo -k
JOB=bordes-fallo
mkdir -p resultados/prueba-fallo
kubectl describe job "$JOB" > resultados/prueba-fallo/describe-job.txt
kubectl get pods -l "job=$JOB" -o wide > resultados/prueba-fallo/pods.txt
kubectl get job "$JOB" -o jsonpath='{.status}' > resultados/prueba-fallo/status.json
cat resultados/prueba-fallo/pods.txt
echo; grep -iE "index|Pods Statuses|Completed Indexes|Failed" resultados/prueba-fallo/describe-job.txt || true
