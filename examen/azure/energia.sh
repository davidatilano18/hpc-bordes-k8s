#!/usr/bin/env bash
# Enciende o apaga (desasigna) las 3 VMs. Apagadas con "deallocate" no cobran cómputo, solo disco.
# Uso: bash examen/azure/energia.sh apagar | encender | estado
set -euo pipefail
source "$(dirname "$0")/comun.sh"
case "${1:-estado}" in
  apagar)   az vm deallocate -g "$GRUPO" -n "${NODOS[@]}" --no-wait -o none 2>/dev/null \
              || for n in "${NODOS[@]}"; do az vm deallocate -g "$GRUPO" -n "$n" --no-wait; done ;;
  encender) for n in "${NODOS[@]}"; do az vm start -g "$GRUPO" -n "$n" --no-wait; done ;;
  estado)   ;;
  *) echo "uso: $0 apagar|encender|estado" >&2; exit 2 ;;
esac
az vm list -d -g "$GRUPO" --query "[].{nodo:name, estado:powerState, ip:publicIps}" -o table
