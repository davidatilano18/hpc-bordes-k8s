# Variables y funciones de los scripts del examen (se carga con "source").
EXAMEN="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RAIZ="$(cd "$EXAMEN/.." && pwd)"
source "$EXAMEN/azure/comun.sh"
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
