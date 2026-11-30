#!/usr/bin/env bash
# Fase 1: prueba sin Kubernetes, simulando 4 índices con un ciclo en la terminal.
# Uso: bash scripts/probar-local.sh [estrategia] [limite]
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
cargar_dataset
ESTRATEGIA=${1:-block} LIMITE=${2:-200}
SALIDA=datos/salida/local-$ESTRATEGIA
rm -rf "$SALIDA"
for i in 0 1 2 3; do
  "$PY" app/worker.py --indice "$i" --tareas 4 --estrategia "$ESTRATEGIA" \
    --entrada "datos/entrada/$CARPETA" --salida "$SALIDA" --limite "$LIMITE" --guardar-bordes
done
"$PY" app/merge.py "$SALIDA"
echo "Mosaico en $SALIDA/mosaico.png"
