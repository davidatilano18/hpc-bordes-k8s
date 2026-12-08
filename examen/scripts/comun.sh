# Variables y funciones de los scripts del examen (se carga con "source").
EXAMEN="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RAIZ="$(cd "$EXAMEN/.." && pwd)"
source "$EXAMEN/azure/comun.sh"
# Ruta B en DigitalOcean: si existen las IPs de los droplets, se usan sus funciones en lugar de las de Azure.
if [[ -f $EXAMEN/digitalocean/nodos.env ]]; then
  source "$EXAMEN/digitalocean/comun.sh"
# Variante local (3 VMs de VirtualBox con Vagrant): si existe local/ssh-config, se usa en lugar de Azure.
elif [[ -f $EXAMEN/local/ssh-config ]]; then
  declare -A IP_LOCAL=([lider]=192.168.56.10 [worker1]=192.168.56.11 [worker2]=192.168.56.12)
  ip_publica() { echo "${IP_LOCAL[$1]}"; }
  ip_privada() { echo "${IP_LOCAL[$1]}"; }
  ssh_nodo() { local n=$1; shift; ssh -F "$EXAMEN/local/ssh-config" -o ConnectTimeout=15 "$n" "$@"; }
  scp_a() { scp -F "$EXAMEN/local/ssh-config" "$2" "$1:$3"; }
fi
export KUBECONFIG="$EXAMEN/kubeconfig"
IMAGEN=${IMAGEN:-ghcr.io/davidatilano18/bordes:1.0}
if [[ -x $RAIZ/.venv/Scripts/python ]]; then PY=$RAIZ/.venv/Scripts/python
elif [[ -x $RAIZ/.venv/bin/python ]]; then PY=$RAIZ/.venv/bin/python
else PY=python3; fi

a_epoch() { date -u -d "$1" +%s; }

# Carpeta y número de fotos del dataset que está en el NFS del líder.
cargar_dataset() {
  eval "$(ssh_nodo lider 'cat /srv/datos/dataset.env')"
  export DATASET CARPETA N_FOTOS
}

# La API y el SSH del clúster van por internet: un corte breve de red no debe tirar una corrida de 5 minutos.
# Se reintenta hasta 5 veces cada llamada a kubectl, ssh y scp.
reintentar() { local i; for i in 1 2 3 4; do "$@" && return 0; sleep 3; done; "$@"; }
kubectl() { reintentar command kubectl "$@"; }
eval "$(declare -f ssh_nodo | sed '1s/ssh_nodo/_ssh_nodo_base/')"
ssh_nodo() { reintentar _ssh_nodo_base "$@"; }
eval "$(declare -f scp_a | sed '1s/scp_a/_scp_a_base/')"
scp_a() { reintentar _scp_a_base "$@"; }
