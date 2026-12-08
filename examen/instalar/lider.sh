#!/usr/bin/env bash
# Se corre EN EL LÍDER (Ubuntu 22.04/24.04), con sudo.
# Instala k3s en modo servidor y un servidor NFS que comparte /srv/datos con la red del clúster.
#
# Uso: sudo bash lider.sh <red_del_cluster> [ip_publica_para_el_certificado]
#   ej. Azure:   sudo bash lider.sh 10.20.1.0/24 20.120.33.4
#   ej. laptops: sudo bash lider.sh 192.168.1.0/24
set -euo pipefail
RED=${1:?indica la red del clúster, p. ej. 10.20.1.0/24}
IP_PUBLICA=${2:-}

# --- NFS: /srv/datos con entrada/ (fotos) y salida/ (resultados) --------------------------
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nfs-kernel-server curl unzip python3-pil >/dev/null
mkdir -p /srv/datos/entrada /srv/datos/salida
chmod -R 777 /srv/datos                      # los pods escriben como el usuario 1000
grep -q "^/srv/datos " /etc/exports || echo "/srv/datos $RED(rw,sync,no_subtree_check,no_root_squash)" >> /etc/exports
exportfs -ra
systemctl enable --now nfs-server >/dev/null
echo "NFS exportado:"; exportfs -v

# --- k3s servidor ------------------------------------------------------------------------
EXTRA=""
[[ -n $IP_PUBLICA ]] && EXTRA="--tls-san $IP_PUBLICA"   # para usar kubectl desde la laptop
# VMs locales con dos tarjetas (NAT + red privada): k3s debe anunciar la IP privada y Flannel usar esa tarjeta.
[[ -n ${NODE_IP:-} ]] && EXTRA="$EXTRA --node-ip $NODE_IP --tls-san $NODE_IP"
[[ -n ${IFACE:-} ]] && EXTRA="$EXTRA --flannel-iface $IFACE"
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --write-kubeconfig-mode 644 --node-name $(hostname) $EXTRA" sh -
until kubectl get nodes >/dev/null 2>&1; do sleep 2; done
kubectl get nodes -o wide
echo
echo "Token para unir los workers (guárdalo):"
cat /var/lib/rancher/k3s/server/node-token
