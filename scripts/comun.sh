# Funciones y variables compartidas por los scripts (se carga con "source").
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLUSTER=bordes
export PATH="$HOME/bin:$PATH"   # kind instalado en ~/bin

# Python del host para merge.py y analyze.py: el del entorno virtual si existe.
if [[ -x $RAIZ/.venv/Scripts/python ]]; then PY=$RAIZ/.venv/Scripts/python
elif [[ -x $RAIZ/.venv/bin/python ]]; then PY=$RAIZ/.venv/bin/python
else PY=python3; fi

# Ruta de datos/ como la entiende Docker (en Windows con Git Bash: C:/Users/...).
ruta_host() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }

cargar_dataset() {
  [[ -f $RAIZ/datos/dataset.env ]] || { echo "falta datos/dataset.env: corre scripts/descargar-datos.sh" >&2; exit 1; }
  # shellcheck disable=SC1091
  source "$RAIZ/datos/dataset.env"
}

# Convierte una fecha RFC 3339 de Kubernetes a segundos desde la época.
a_epoch() { date -u -d "$1" +%s; }
