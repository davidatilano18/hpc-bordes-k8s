#!/usr/bin/env bash
# Ruta B: crea en Azure las 3 VMs Linux del clúster (lider, worker1, worker2) en una misma red privada.
#
# Red: todas las VMs comparten la subred 10.20.1.0/24, así que entre ellas hay tráfico libre
# (incluye 6443/TCP, 10250/TCP y 8472/UDP que usa k3s). Desde internet solo se abren SSH (22) y la API
# de Kubernetes (6443), y únicamente para la IP pública de quien corre el script.
#
# Uso: bash examen/azure/crear-vms.sh      (requiere "az login" con la suscripción Azure for Students)
set -euo pipefail
source "$(dirname "$0")/comun.sh"

az account show --query "{suscripcion:name, estado:state}" -o table
MI_IP=$(curl -fsS https://api.ipify.org)
echo "IP pública de esta máquina: $MI_IP (solo ella podrá entrar por SSH y a la API)"

# Cuota: 3 VMs de 2 vCPU = 6 vCPU. Azure for Students suele limitar los vCPU por región.
az vm list-usage -l "$UBICACION" --query "[?localName=='Total Regional vCPUs'].{usados:currentValue, limite:limit}" -o table

[[ -f $LLAVE ]] || ssh-keygen -t ed25519 -N "" -C "hpc-bordes" -f "$LLAVE"

az group create -n "$GRUPO" -l "$UBICACION" -o none
az network vnet create -g "$GRUPO" -n "$VNET" --address-prefix 10.20.0.0/16 \
  --subnet-name "$SUBRED" --subnet-prefix 10.20.1.0/24 -o none
az network nsg create -g "$GRUPO" -n "$NSG" -o none
az network nsg rule create -g "$GRUPO" --nsg-name "$NSG" -n ssh-y-api --priority 100 \
  --source-address-prefixes "$MI_IP/32" --destination-port-ranges 22 6443 --protocol Tcp --access Allow -o none
az network vnet subnet update -g "$GRUPO" --vnet-name "$VNET" -n "$SUBRED" --network-security-group "$NSG" -o none

for nodo in "${NODOS[@]}"; do
  echo "== creando $nodo ($TAMANO, $IMAGEN_VM)"
  az vm create -g "$GRUPO" -n "$nodo" --computer-name "$nodo" --image "$IMAGEN_VM" --size "$TAMANO" \
    --vnet-name "$VNET" --subnet "$SUBRED" --nsg "" --public-ip-sku Standard \
    --admin-username "$USUARIO" --ssh-key-values "$LLAVE.pub" --os-disk-size-gb 30 -o none
done

echo; echo "Nodos:"
for nodo in "${NODOS[@]}"; do echo "  $nodo  pública $(ip_publica "$nodo")  privada $(ip_privada "$nodo")"; done
echo "Siguiente paso: bash examen/instalar/montar-cluster.sh"
