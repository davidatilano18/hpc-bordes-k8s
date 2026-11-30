#!/usr/bin/env bash
# Borra TODO lo del examen en Azure (VMs, discos, IPs, red) eliminando el grupo de recursos,
# y guarda la evidencia de que ya no existe. Correr al terminar la defensa.
# Uso: bash examen/azure/borrar-todo.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$(dirname "$0")/../.."
mkdir -p examen/evidencias
az resource list -g "$GRUPO" --query "[].{tipo:type, nombre:name}" -o table | tee examen/evidencias/recursos-antes-de-borrar.txt
read -r -p "¿Borrar el grupo $GRUPO y todo su contenido? Escribe BORRAR: " ok
[[ $ok == BORRAR ]] || { echo "Cancelado"; exit 1; }
az group delete -n "$GRUPO" --yes
{ date; echo "az group exists -n $GRUPO -> $(az group exists -n "$GRUPO")"; } | tee examen/evidencias/limpieza.txt
