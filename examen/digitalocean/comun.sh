# Variables y funciones de los scripts de DigitalOcean (se carga con "source").
REGION=${REGION:-nyc1}
TAMANO=${TAMANO:-s-2vcpu-4gb}               # 2 vCPU, 4 GiB por droplet
ETIQUETA=hpc-bordes
LLAVE=${LLAVE:-$HOME/.ssh/hpc_bordes}
USUARIO=root                                  # usuario por defecto de los droplets
NODOS=(lider worker1 worker2)                # el líder también corre pods: 3 nodos de cómputo
DO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Llamada a la API REST de DigitalOcean con el token de ~/.do-token.
do_api() {
  local metodo=$1 ruta=$2 cuerpo=${3:-}
  local token; token=$(tr -d ' \r\n' < "$HOME/.do-token")
  if [[ -n $cuerpo ]]; then
    curl -fsS -X "$metodo" "https://api.digitalocean.com/v2$ruta" -H "Authorization: Bearer $token" \
      -H "Content-Type: application/json" -d "$cuerpo"
  else
    curl -fsS -X "$metodo" "https://api.digitalocean.com/v2$ruta" -H "Authorization: Bearer $token"
  fi
}

# Imprime lider_PUB=..., lider_PRIV=..., etc. de los droplets con la etiqueta del examen.
listar_nodos() {
  do_api GET "/droplets?tag_name=$ETIQUETA&per_page=50" | python -I -c "
import sys, json
for d in json.load(sys.stdin)['droplets']:
    ips = {n['type']: n['ip_address'] for n in d['networks']['v4']}
    print(f\"{d['name']}_PUB={ips.get('public','')}\")
    print(f\"{d['name']}_PRIV={ips.get('private','')}\")
" | tr -d '\r'
}

ip_publica() { local v="${1}_PUB"; ( source "$DO_DIR/nodos.env"; echo "${!v}" ); }
ip_privada() { local v="${1}_PRIV"; ( source "$DO_DIR/nodos.env"; echo "${!v}" ); }
ssh_nodo() { local n=$1; shift; ssh -i "$LLAVE" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 "root@$(ip_publica "$n")" "$@"; }
scp_a() { scp -i "$LLAVE" -o StrictHostKeyChecking=accept-new "$2" "root@$(ip_publica "$1"):$3"; }
