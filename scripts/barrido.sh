#!/usr/bin/env bash
# Barrido de experimentos: 3 estrategias x 4 niveles de paralelismo x 3 repeticiones = 36 Jobs,
# siempre con 16 tareas sobre todas las fotos del dataset, sin guardar imágenes de bordes.
# Agrega una fila por corrida a resultados/tiempos.csv. Si se interrumpe, al volver a correrlo
# se salta las combinaciones que ya están en el CSV.
# Uso: bash scripts/barrido.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
cargar_dataset

CSV=resultados/tiempos.csv
mkdir -p resultados resultados/corridas
[[ -s $CSV ]] || echo "corrida,dataset,estrategia,parallelism,completions,repeticion,T_s,desbalance_I,list_seconds_medio,arranque_s,nodos,job_start,job_completion" > "$CSV"

for rep in 1 2 3; do                      # la repetición va por fuera para repartir el ruido
  for estrategia in block cyclic lpt; do
    for p in 1 2 4 8; do
      corrida="${estrategia}-p${p}-r${rep}"
      if grep -q "^$corrida," "$CSV"; then echo "== $corrida ya está, se salta"; continue; fi
      echo "== $corrida ($(date +%H:%M:%S))"
      linea=$(bash scripts/correr-job.sh -e "$estrategia" -p "$p" -t 16 -c "$corrida" | tee /dev/stderr | grep '^RESULTADO;')
      IFS=';' read -r _ c e pp t T I L A N ini fin <<< "$linea"
      echo "$c,$DATASET,$e,$pp,$t,$rep,$T,$I,$L,$A,$N,$ini,$fin" >> "$CSV"
      # se conservan los resúmenes de cada corrida; las partes pesadas se borran
      mkdir -p "resultados/corridas/$corrida"
      cp "datos/salida/$corrida/summary.json" "datos/salida/$corrida/pods.txt" "resultados/corridas/$corrida/"
      # de la primera repetición se guarda también el detalle por foto (pregunta 2 del análisis)
      [[ $rep == 1 ]] && cp "datos/salida/$corrida/resultados.csv" "resultados/corridas/$corrida/"
      rm -rf "datos/salida/$corrida"
    done
  done
done
echo "Barrido terminado: $(($(wc -l < "$CSV") - 1)) corridas en $CSV"
