#!/usr/bin/env bash
# Se corre EN CADA WORKER (Ubuntu 22.04/24.04), con sudo.
# Instala el cliente NFS, comprueba que el NFS del líder se monta a mano y une la máquina al clúster k3s.
#
# Uso: sudo bash worker.sh <ip_privada_del_lider> <token>
set -euo pipefail
LIDER=${1:?indica la IP del líder}
TOKEN=${2:?indica el token (en el líder: /var/lib/rancher/k3s/server/node-token)}

apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nfs-common curl >/dev/null

# Prueba manual del NFS (evidencia de la Parte 1): montar, listar y desmontar.
mkdir -p /mnt/prueba-nfs
mount -t nfs "$LIDER:/srv/datos" /mnt/prueba-nfs
echo "NFS montado desde $LIDER:"; ls -la /mnt/prueba-nfs; df -h /mnt/prueba-nfs | tail -1
umount /mnt/prueba-nfs

# VMs locales con dos tarjetas (NAT + red privada): se anuncia la IP privada y Flannel usa esa tarjeta.
EXTRA=""
[[ -n ${NODE_IP:-} ]] && EXTRA="$EXTRA --node-ip $NODE_IP"
[[ -n ${IFACE:-} ]] && EXTRA="$EXTRA --flannel-iface $IFACE"
curl -sfL https://get.k3s.io | K3S_URL="https://$LIDER:6443" K3S_TOKEN="$TOKEN" \
  INSTALL_K3S_EXEC="agent --node-name $(hostname) $EXTRA" sh -
echo "Worker $(hostname) unido al clúster de $LIDER"
