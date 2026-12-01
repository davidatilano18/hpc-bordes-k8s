#!/usr/bin/env bash
# Deja todo listo para la demostración en vivo (correr unos minutos ANTES de presentar):
#   1. espera a que Docker responda (abre Docker Desktop si estás en Windows),
#   2. enciende los nodos de kind si están apagados o crea el clúster si no existe,
#   3. espera a que los 4 nodos estén Ready y confirma que tienen la imagen bordes:1.0,
#   4. revisa que estén las fotos y borra Jobs viejos para que "kubectl get pods" salga limpio.
# La demo no necesita internet: la imagen y las fotos ya están en la laptop.
# Uso: bash scripts/preparar-demo.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"

if ! docker info >/dev/null 2>&1; then
  echo "Docker no responde; abriendo Docker Desktop..."
  [[ -x "/c/Program Files/Docker/Docker/Docker Desktop.exe" ]] && "/c/Program Files/Docker/Docker/Docker Desktop.exe" &
  for _ in $(seq 1 60); do docker info >/dev/null 2>&1 && break; sleep 3; done
  docker info >/dev/null 2>&1 || { echo "Docker no arrancó; ábrelo a mano y vuelve a correr esto" >&2; exit 1; }
fi

if ! kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  echo "No existe el clúster: se crea (unos 2 minutos)"
  bash scripts/crear-cluster.sh
else
  for n in $(docker ps -a --filter "label=io.x-k8s.kind.cluster=$CLUSTER" --format '{{.Names}}'); do
    [[ $(docker inspect -f '{{.State.Running}}' "$n") == true ]] || { echo "Encendiendo $n"; docker start "$n" >/dev/null; }
  done
fi
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl wait --for=condition=Ready node --all --timeout=180s
for n in $(kind get nodes --name "$CLUSTER" | grep worker); do
  MSYS_NO_PATHCONV=1 docker exec "$n" crictl images 2>/dev/null | grep -q "bordes" \
    || { echo "Cargando la imagen en $n"; kind load docker-image bordes:1.0 --name "$CLUSTER" --nodes "$n"; }
done
cargar_dataset
echo "Fotos: $(find "datos/entrada/$CARPETA" -type f | wc -l) en datos/entrada/$CARPETA"
kubectl delete jobs --all --wait=true >/dev/null
echo
kubectl get nodes
echo
echo "Todo listo. Para la demo: bash scripts/demo.sh"
