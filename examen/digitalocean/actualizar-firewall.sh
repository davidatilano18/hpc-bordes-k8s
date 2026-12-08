#!/usr/bin/env bash
# Cambia la IP autorizada en el firewall del clúster (SSH 22 y API 6443) por la IP pública actual de esta laptop.
# Hace falta al cambiar de red (casa -> universidad), porque desde internet solo entra la IP autorizada.
# Uso: bash examen/digitalocean/actualizar-firewall.sh
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/comun.sh"
MI_IP=$(curl -fsS https://api.ipify.org)
FW=$(do_api GET /firewalls | python -I -c "import sys,json;print(next(f['id'] for f in json.load(sys.stdin)['firewalls'] if f['name']=='hpc-bordes-fw'))" | tr -d '\r')
do_api GET "/firewalls/$FW" | python -I -c "
import sys, json
fw = json.load(sys.stdin)['firewall']
for r in fw['inbound_rules']:
    if r['ports'] in ('22', '6443'):
        r['sources'] = {'addresses': ['$MI_IP/32']}
body = {k: fw[k] for k in ('name', 'inbound_rules', 'outbound_rules', 'tags')}
print(json.dumps(body))" > /tmp/fw.json
do_api PUT "/firewalls/$FW" "$(cat /tmp/fw.json)" >/dev/null
echo "Firewall actualizado: SSH y API de Kubernetes abiertos solo para $MI_IP"
KUBECONFIG="$DIR/../kubeconfig" kubectl get nodes
