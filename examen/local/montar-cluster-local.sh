#!/usr/bin/env bash
# Ruta A (variante local): monta el clúster k3s sobre las 3 VMs de VirtualBox ya encendidas (vagrant up).
#   1. Genera local/ssh-config para entrar por SSH a cada VM (lo usan también los scripts de scripts/).
#   2. Instala k3s servidor + NFS en el líder, anunciando la IP privada 192.168.56.10.
#   3. Une worker1 y worker2 (cada uno prueba antes el NFS a mano).
#   4. Descarga el dataset del equipo directamente en el NFS del líder.
#   5. Copia el kubeconfig a examen/kubeconfig para usar kubectl desde la laptop.
# Guarda las salidas como evidencia en examen/evidencias/.
#
# Uso (desde la raíz del repo): bash examen/local/montar-cluster-local.sh [dataset]   (por defecto coco)
set -euo pipefail
LOCAL="$(cd "$(dirname "$0")" && pwd)"
EXAMEN="$(cd "$LOCAL/.." && pwd)"
cd "$LOCAL"
DATASET=${1:-coco}
RED=192.168.56.0/24
LIDER_IP=192.168.56.10
mkdir -p "$EXAMEN/evidencias"

vagrant ssh-config > ssh-config
S() { local n=$1; shift; ssh -F "$LOCAL/ssh-config" "$n" "$@"; }
C() { scp -F "$LOCAL/ssh-config" "$2" "$1:$3"; }
# Tarjeta de la red privada dentro de cada VM (la que tiene la IP 192.168.56.x).
iface() { S "$1" "ip -o -4 addr show | awk '/192\\.168\\.56\\./{print \$2}'" | tr -d '\r'; }

echo "== líder ($LIDER_IP)"
C lider "$EXAMEN/instalar/lider.sh" /tmp/lider.sh
S lider "sudo NODE_IP=$LIDER_IP IFACE=$(iface lider) bash /tmp/lider.sh $RED" | tee "$EXAMEN/evidencias/instalacion-lider.txt"
TOKEN=$(S lider "sudo cat /var/lib/rancher/k3s/server/node-token" | tr -d '\r')

declare -A IPS=([worker1]=192.168.56.11 [worker2]=192.168.56.12)
for w in worker1 worker2; do
  echo "== $w (${IPS[$w]})"
  C "$w" "$EXAMEN/instalar/worker.sh" /tmp/worker.sh
  S "$w" "sudo NODE_IP=${IPS[$w]} IFACE=$(iface "$w") bash /tmp/worker.sh $LIDER_IP $TOKEN" | tee "$EXAMEN/evidencias/instalacion-$w.txt"
done

echo "== dataset $DATASET en el NFS del líder"
C lider "$EXAMEN/../scripts/descargar-datos.sh" /tmp/descargar-datos.sh
S lider "sudo mkdir -p /srv/scripts && sudo cp /tmp/descargar-datos.sh /srv/scripts/ && cd /srv && sudo bash scripts/descargar-datos.sh $DATASET && sudo chmod -R 777 /srv/datos" \
  | tail -3 | tee "$EXAMEN/evidencias/dataset-nfs.txt"

S lider "sudo cat /etc/rancher/k3s/k3s.yaml" | tr -d '\r' | sed "s/127.0.0.1/$LIDER_IP/" > "$EXAMEN/kubeconfig"
export KUBECONFIG="$EXAMEN/kubeconfig"
kubectl get nodes -o wide | tee "$EXAMEN/evidencias/get-nodes.txt"
echo "Listo. Para usar kubectl desde aquí: export KUBECONFIG=examen/kubeconfig"
