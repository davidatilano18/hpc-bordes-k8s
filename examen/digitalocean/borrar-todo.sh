#!/usr/bin/env bash
# Ruta B (DigitalOcean): borra los droplets y el firewall del examen y deja evidencia de que no queda nada.
# Uso: bash examen/digitalocean/borrar-todo.sh
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/comun.sh"
EV="$DIR/../evidencias/limpieza.txt"
{
  echo "Limpieza: $(date -u +%FT%TZ)"
  do_api DELETE "/droplets?tag_name=$ETIQUETA" && echo "droplets con la etiqueta $ETIQUETA: borrados"
  FW=$(do_api GET /firewalls | python -I -c "import sys,json;print(' '.join(f['id'] for f in json.load(sys.stdin)['firewalls'] if f['name']=='hpc-bordes-fw'))")
  for id in $FW; do do_api DELETE "/firewalls/$id" && echo "firewall $id: borrado"; done
  sleep 15
  echo "Droplets restantes con la etiqueta: $(do_api GET "/droplets?tag_name=$ETIQUETA" | python -I -c 'import sys,json;print(len(json.load(sys.stdin)["droplets"]))')"
  echo "Saldo de la cuenta:"; do_api GET /customers/my/balance
} | tee "$EV"
