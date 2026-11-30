#!/usr/bin/env bash
# Corrida de demostración (fase 2): 8 tareas, 4 en paralelo, 400 fotos, guardando los bordes.
# Muestra en qué nodo corrió cada índice y deja el mosaico en resultados/mosaico.png.
# Uso: bash scripts/demo.sh [estrategia]
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
bash scripts/correr-job.sh -e "${1:-block}" -p 4 -t 8 -n 400 -g -c demo -k
echo; cat datos/salida/demo/pods.txt
mkdir -p resultados
cp datos/salida/demo/mosaico.png resultados/mosaico.png
cp datos/salida/demo/pods.txt resultados/demo-pods.txt
cp datos/salida/demo/summary.json resultados/demo-summary.json
cp datos/salida/demo/resultados.csv resultados/demo-resultados.csv
echo "Mosaico en resultados/mosaico.png"
