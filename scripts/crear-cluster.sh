#!/usr/bin/env bash
# Crea el clúster kind (1 control-plane + 3 workers) con datos/ montada en /data
# y carga la imagen bordes:1.0 en los nodos.
# Uso: bash scripts/crear-cluster.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"

docker image inspect bordes:1.0 >/dev/null 2>&1 || docker build -t bordes:1.0 app

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  echo "El clúster $CLUSTER ya existe"
else
  export DATOS_HOST; DATOS_HOST="$(ruta_host "$RAIZ/datos")"
  envsubst < k8s/kind-config.yaml.tpl > k8s/kind-config.generado.yaml
  kind create cluster --config k8s/kind-config.generado.yaml --wait 120s
fi
kind load docker-image bordes:1.0 --name "$CLUSTER"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl get nodes -o wide
