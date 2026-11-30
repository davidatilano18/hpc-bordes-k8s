#!/usr/bin/env bash
# Parte 3: barrido en el clúster real. Estrategias block y lpt, 16 tareas, 3 repeticiones y parallelism
# 1, 2, 4, 6 y 8 (6 = núcleos totales de 3 VMs de 2 vCPU; se puede cambiar con PARALELOS="...").
# Escribe examen/resultados/tiempos-cluster.csv (mismas columnas que resultados/tiempos.csv de kind).
# Si se interrumpe, al volver a correrlo se salta lo que ya está en el CSV.
# Uso: bash examen/scripts/barrido.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
cargar_dataset
PARALELOS=${PARALELOS:-"1 2 4 6 8"}
CSV=examen/resultados/tiempos-cluster.csv
mkdir -p examen/resultados/corridas
[[ -s $CSV ]] || echo "corrida,dataset,estrategia,parallelism,completions,repeticion,T_s,desbalance_I,list_seconds_medio,arranque_s,nodos,job_start,job_completion" > "$CSV"

for rep in 1 2 3; do
  for estrategia in block lpt; do
    for p in $PARALELOS; do
      corrida="${estrategia}-p${p}-r${rep}"
      if grep -q "^$corrida," "$CSV"; then echo "== $corrida ya está, se salta"; continue; fi
      echo "== $corrida ($(date +%H:%M:%S))"
      linea=$(bash examen/scripts/correr-job.sh -e "$estrategia" -p "$p" -t 16 -c "$corrida" | tee /dev/stderr | grep '^RESULTADO;')
      IFS=';' read -r _ c e pp t T I L A N ini fin <<< "$linea"
      echo "$c,$DATASET,$e,$pp,$t,$rep,$T,$I,$L,$A,$N,$ini,$fin" >> "$CSV"
      mkdir -p "examen/resultados/corridas/$corrida"
      cp examen/salidas/"$corrida"/{summary.json,pods.txt,recursos.txt} "examen/resultados/corridas/$corrida/"
      [[ $rep == 1 ]] && cp "examen/salidas/$corrida/resultados.csv" "examen/resultados/corridas/$corrida/"
      ssh_nodo lider "sudo rm -rf /srv/datos/salida/$corrida"
    done
  done
done
echo "Barrido terminado: $(($(wc -l < "$CSV") - 1)) corridas en $CSV"
