#!/usr/bin/env bash
# Ruta B (DigitalOcean): monta el clúster k3s sobre los droplets ya creados (crear-vms.sh), por SSH.
#   1. k3s servidor + NFS en el líder, anunciando su IP privada de la VPC (eth1).
#   2. Une worker1 y worker2 por la red privada (cada uno prueba antes el NFS a mano).
#   3. Descarga el dataset del equipo directamente en el NFS del líder.
#   4. Copia el kubeconfig a examen/kubeconfig (apunta a la IP pública del líder, puerto 6443).
# Guarda las salidas como evidencia en examen/evidencias/.
#
# Uso (desde la raíz del repo): bash examen/digitalocean/montar-cluster-do.sh [dataset]   (por defecto coco)
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
EXAMEN="$(cd "$DIR/.." && pwd)"
source "$DIR/comun.sh"
mkdir -p "$EXAMEN/evidencias"
DATASET=${1:-coco}

LIDER_PUB=$(ip_publica lider); LIDER_PRIV=$(ip_privada lider)
RED=$(echo "$LIDER_PRIV" | awk -F. '{print $1"."$2".0.0/16"}')   # VPC de la región
# Tarjeta que tiene la IP privada de la VPC (en DigitalOcean suele ser eth1).
iface() { ssh_nodo "$1" "ip -o -4 addr show | grep -F ' $(ip_privada "$1")/' | awk '{print \$2}'" | tr -d '\r'; }

echo "== esperando SSH en los droplets"
for n in "${NODOS[@]}"; do until ssh_nodo "$n" true 2>/dev/null; do sleep 5; done; echo "  $n listo"; done

echo "== líder: pública $LIDER_PUB, privada $LIDER_PRIV, red $RED"
scp_a lider "$EXAMEN/instalar/lider.sh" /tmp/lider.sh
ssh_nodo lider "NODE_IP=$LIDER_PRIV IFACE=$(iface lider) bash /tmp/lider.sh $RED $LIDER_PUB" | tee "$EXAMEN/evidencias/instalacion-lider.txt"
TOKEN=$(ssh_nodo lider "cat /var/lib/rancher/k3s/server/node-token" | tr -d '\r')

for w in worker1 worker2; do
  echo "== $w (privada $(ip_privada "$w"))"
  scp_a "$w" "$EXAMEN/instalar/worker.sh" /tmp/worker.sh
  ssh_nodo "$w" "NODE_IP=$(ip_privada "$w") IFACE=$(iface "$w") bash /tmp/worker.sh $LIDER_PRIV $TOKEN" | tee "$EXAMEN/evidencias/instalacion-$w.txt"
done

echo "== dataset $DATASET en el NFS del líder"
scp_a lider "$EXAMEN/../scripts/descargar-datos.sh" /tmp/descargar-datos.sh
ssh_nodo lider "mkdir -p /srv/scripts && cp /tmp/descargar-datos.sh /srv/scripts/ && cd /srv && bash scripts/descargar-datos.sh $DATASET && chmod -R 777 /srv/datos" \
  | tail -3 | tee "$EXAMEN/evidencias/dataset-nfs.txt"

ssh_nodo lider "cat /etc/rancher/k3s/k3s.yaml" | tr -d '\r' | sed "s/127.0.0.1/$LIDER_PUB/" > "$EXAMEN/kubeconfig"
export KUBECONFIG="$EXAMEN/kubeconfig"
kubectl get nodes -o wide | tee "$EXAMEN/evidencias/get-nodes.txt"
echo "Listo. Para usar kubectl desde aquí: export KUBECONFIG=examen/kubeconfig"
