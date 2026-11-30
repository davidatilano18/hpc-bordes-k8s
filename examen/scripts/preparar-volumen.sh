#!/usr/bin/env bash
# Crea el PV NFS (ReadWriteMany) y su PVC, y guarda la evidencia de que el PVC queda Bound.
# Uso: bash examen/scripts/preparar-volumen.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
export NFS_SERVER; NFS_SERVER=$(ip_privada lider)
envsubst < examen/k8s/pv-pvc.yaml.tpl | kubectl apply -f -
kubectl wait --for=jsonpath='{.status.phase}'=Bound pvc/datos --timeout=60s
mkdir -p examen/evidencias
kubectl get pv,pvc -o wide | tee examen/evidencias/pv-pvc.txt
