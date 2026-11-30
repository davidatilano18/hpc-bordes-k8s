#!/usr/bin/env bash
# Ruta B: monta todo el clúster desde la laptop por SSH, con las VMs ya creadas (azure/crear-vms.sh).
#   1. Instala k3s servidor y NFS en el líder.
#   2. Une worker1 y worker2 (cada uno prueba antes el NFS a mano).
#   3. Descarga el dataset del equipo directamente en el NFS.
#   4. Copia el kubeconfig a examen/kubeconfig para usar kubectl desde la laptop.
# Guarda las salidas como evidencia en examen/evidencias/.
#
# Uso: bash examen/instalar/montar-cluster.sh [dataset]     (por defecto coco)
set -euo pipefail
DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$DIR/azure/comun.sh"
cd "$DIR/.."
DATASET=${1:-coco}
mkdir -p examen/evidencias

LIDER_PUB=$(ip_publica lider); LIDER_PRIV=$(ip_privada lider)
echo "== líder: $LIDER_PUB (privada $LIDER_PRIV)"
scp_a lider examen/instalar/lider.sh /tmp/lider.sh
ssh_nodo lider "sudo bash /tmp/lider.sh 10.20.1.0/24 $LIDER_PUB" | tee examen/evidencias/instalacion-lider.txt
TOKEN=$(ssh_nodo lider "sudo cat /var/lib/rancher/k3s/server/node-token")

for w in worker1 worker2; do
  echo "== $w"
  scp_a "$w" examen/instalar/worker.sh /tmp/worker.sh
  ssh_nodo "$w" "sudo bash /tmp/worker.sh $LIDER_PRIV $TOKEN" | tee "examen/evidencias/instalacion-$w.txt"
done

echo "== dataset $DATASET en el NFS del líder"
scp_a lider scripts/descargar-datos.sh /tmp/descargar-datos.sh
# El script espera la estructura del repositorio: se ejecuta en /srv con datos/ -> /srv/datos.
ssh_nodo lider "sudo mkdir -p /srv/scripts && sudo cp /tmp/descargar-datos.sh /srv/scripts/ && cd /srv && sudo bash scripts/descargar-datos.sh $DATASET && sudo chmod -R 777 /srv/datos" \
  | tail -3 | tee examen/evidencias/dataset-nfs.txt

ssh_nodo lider "sudo cat /etc/rancher/k3s/k3s.yaml" | sed "s/127.0.0.1/$LIDER_PUB/" > examen/kubeconfig
export KUBECONFIG="$DIR/kubeconfig"
kubectl get nodes -o wide | tee examen/evidencias/get-nodes.txt
echo "Listo. Para usar kubectl desde aquí: export KUBECONFIG=examen/kubeconfig"
