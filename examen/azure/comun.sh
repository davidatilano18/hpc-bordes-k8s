# Variables compartidas por los scripts de Azure (se carga con "source").
# Se pueden cambiar con variables de entorno antes de correr cualquier script.
GRUPO=${GRUPO:-hpc-bordes-we}                 # grupo de recursos: todo el examen vive aquí y se borra junto
UBICACION=${UBICACION:-westeurope}             # región (Azure for Students limita algunas; ver crear-vms.sh)
TAMANO=${TAMANO:-Standard_F2s_v2}          # 2 vCPU, 4 GiB por VM (B2s no tenía capacidad para la cuenta)
IMAGEN_VM=${IMAGEN_VM:-Ubuntu2404}
USUARIO=${USUARIO:-azureuser}
LLAVE=${LLAVE:-$HOME/.ssh/hpc_bordes}      # llave SSH propia del examen
VNET=hpc-vnet
SUBRED=nodos
NSG=hpc-nsg
NODOS=(lider worker1 worker2)              # el líder también corre pods: 3 nodos de cómputo

ip_publica() { az vm show -d -g "$GRUPO" -n "$1" --query publicIps -o tsv; }
ip_privada() { az vm show -d -g "$GRUPO" -n "$1" --query privateIps -o tsv; }
ssh_nodo() { local n=$1; shift; ssh -i "$LLAVE" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 "$USUARIO@$(ip_publica "$n")" "$@"; }
scp_a() { scp -i "$LLAVE" -o StrictHostKeyChecking=accept-new "$2" "$USUARIO@$(ip_publica "$1"):$3"; }
