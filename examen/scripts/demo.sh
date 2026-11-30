#!/usr/bin/env bash
# Parte 2: corrida de demostración (8 tareas, 4 en paralelo, 400 fotos, guardando salidas).
# Evidencia: pods en al menos 3 nodos distintos y el mosaico.
# Uso: bash examen/scripts/demo.sh [estrategia]
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
bash examen/scripts/correr-job.sh -e "${1:-block}" -p 4 -t 8 -n 400 -g -c demo-cluster -k
mkdir -p examen/evidencias examen/resultados
cp examen/salidas/demo-cluster/pods.txt examen/evidencias/demo-pods.txt
cp examen/salidas/demo-cluster/mosaico.png examen/resultados/mosaico-cluster.png
cat examen/evidencias/demo-pods.txt
echo "Nodos usados: $(awk 'NR>1 {print $7}' examen/evidencias/demo-pods.txt | sort -u | tr '\n' ' ')"
