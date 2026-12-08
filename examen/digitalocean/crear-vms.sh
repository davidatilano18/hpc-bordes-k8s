#!/usr/bin/env bash
# Ruta B (DigitalOcean): crea los 3 droplets Ubuntu 24.04 del clúster (lider, worker1, worker2) con la API REST.
#
# Red: los droplets de una misma región quedan en la VPC por defecto (red privada 10.x), donde el tráfico entre
# ellos es libre (k3s 6443/TCP, kubelet 10250/TCP, Flannel 8472/UDP, NFS 2049/TCP). Un firewall de nube con la
# etiqueta hpc-bordes deja entrar desde internet solo SSH (22) y la API de Kubernetes (6443), y únicamente desde
# la IP pública de quien corre el script.
#
# Requisitos: token de la API en ~/.do-token y la llave ~/.ssh/hpc_bordes (se crea si no existe).
# Uso: bash examen/digitalocean/crear-vms.sh      Escribe examen/digitalocean/nodos.env con las IPs.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/comun.sh"

MI_IP=$(curl -fsS https://api.ipify.org)
echo "IP pública de esta máquina: $MI_IP"
[[ -f $LLAVE ]] || ssh-keygen -t ed25519 -N "" -C "hpc-bordes" -f "$LLAVE"

# Llave SSH en la cuenta (se reutiliza si ya existe por su huella).
HUELLA=$(ssh-keygen -l -E md5 -f "$LLAVE.pub" | awk '{print $2}' | sed 's/^MD5://')
if ! do_api GET "/account/keys/$HUELLA" >/dev/null 2>&1; then
  do_api POST /account/keys "{\"name\":\"hpc-bordes\",\"public_key\":\"$(cat "$LLAVE.pub")\"}" >/dev/null
fi

for nodo in "${NODOS[@]}"; do
  echo "== creando $nodo ($TAMANO, $REGION)"
  do_api POST /droplets "{\"name\":\"$nodo\",\"region\":\"$REGION\",\"size\":\"$TAMANO\",\"image\":\"ubuntu-24-04-x64\",
    \"ssh_keys\":[\"$HUELLA\"],\"tags\":[\"$ETIQUETA\"],\"monitoring\":true}" >/dev/null
done

# Firewall: abierto entre los droplets de la etiqueta y para la VPC; desde fuera solo 22 y 6443 para mi IP.
do_api POST /firewalls "{\"name\":\"hpc-bordes-fw\",\"tags\":[\"$ETIQUETA\"],
 \"inbound_rules\":[
  {\"protocol\":\"tcp\",\"ports\":\"22\",\"sources\":{\"addresses\":[\"$MI_IP/32\"]}},
  {\"protocol\":\"tcp\",\"ports\":\"6443\",\"sources\":{\"addresses\":[\"$MI_IP/32\"]}},
  {\"protocol\":\"tcp\",\"ports\":\"all\",\"sources\":{\"tags\":[\"$ETIQUETA\"]}},
  {\"protocol\":\"udp\",\"ports\":\"all\",\"sources\":{\"tags\":[\"$ETIQUETA\"]}},
  {\"protocol\":\"icmp\",\"sources\":{\"tags\":[\"$ETIQUETA\"]}}],
 \"outbound_rules\":[
  {\"protocol\":\"tcp\",\"ports\":\"all\",\"destinations\":{\"addresses\":[\"0.0.0.0/0\",\"::/0\"]}},
  {\"protocol\":\"udp\",\"ports\":\"all\",\"destinations\":{\"addresses\":[\"0.0.0.0/0\",\"::/0\"]}},
  {\"protocol\":\"icmp\",\"destinations\":{\"addresses\":[\"0.0.0.0/0\",\"::/0\"]}}]}" >/dev/null || echo "(el firewall ya existía)"

echo "Esperando a que los droplets tengan IP..."
for _ in $(seq 1 40); do
  listar_nodos > "$DIR/nodos.env.tmp"
  [[ $(grep -c "_PUB=[0-9]" "$DIR/nodos.env.tmp") -eq ${#NODOS[@]} ]] && break
  sleep 5
done
mv "$DIR/nodos.env.tmp" "$DIR/nodos.env"
cat "$DIR/nodos.env"
echo "Siguiente paso: bash examen/digitalocean/montar-cluster-do.sh"
