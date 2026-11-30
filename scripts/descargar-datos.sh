#!/usr/bin/env bash
# Descarga y descomprime el dataset asignado en datos/entrada/ y escribe datos/dataset.env
# con la carpeta de fotos y cuántas hay.
#
# Uso: bash scripts/descargar-datos.sh <dataset>
#   dataset: coco | imagenette | imagewoof | flowers102 | pets | stanforddogs | div2k
# El equipo 7 usa "coco" (COCO 2017, validación: 5,000 fotos).
set -euo pipefail
cd "$(dirname "$0")/.."

DATASET="${1:-coco}"
ENTRADA=datos/entrada
mkdir -p "$ENTRADA" datos/descargas datos/salida

case "$DATASET" in
  coco)         URL=http://images.cocodataset.org/zips/val2017.zip;                         CARPETA=val2017 ;;
  imagenette)   URL=https://s3.amazonaws.com/fast-ai-imageclas/imagenette2.tgz;             CARPETA=imagenette2/val ;;
  imagewoof)    URL=https://s3.amazonaws.com/fast-ai-imageclas/imagewoof2.tgz;              CARPETA=imagewoof2/val ;;
  flowers102)   URL=https://www.robots.ox.ac.uk/~vgg/data/flowers/102/102flowers.tgz;       CARPETA=jpg ;;
  pets)         URL=https://www.robots.ox.ac.uk/~vgg/data/pets/data/images.tar.gz;          CARPETA=images ;;
  stanforddogs) URL=http://vision.stanford.edu/aditya86/ImageNetDogs/images.tar;            CARPETA=Images ;;
  div2k)        URL=https://data.vision.ee.ethz.ch/cvl/DIV2K/DIV2K_valid_HR.zip;            CARPETA=DIV2K_valid_HR ;;
  *) echo "dataset desconocido: $DATASET" >&2; exit 2 ;;
esac

ARCHIVO="datos/descargas/$(basename "$URL")"
if [[ ! -s $ARCHIVO ]]; then
  echo "Descargando $URL"
  curl -fL --retry 3 -C - -o "$ARCHIVO.part" "$URL"
  mv "$ARCHIVO.part" "$ARCHIVO"
fi

if [[ ! -d $ENTRADA/$CARPETA ]]; then
  echo "Descomprimiendo $ARCHIVO"
  case "$ARCHIVO" in
    *.zip) unzip -q "$ARCHIVO" -d "$ENTRADA" ;;
    *)     tar -xf "$ARCHIVO" -C "$ENTRADA" ;;
  esac
fi

N=$(find "$ENTRADA/$CARPETA" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) | wc -l)
BYTES=$(find "$ENTRADA/$CARPETA" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) -printf '%s\n' | awk '{s+=$1} END {print s}')
cat > datos/dataset.env <<EOF
DATASET=$DATASET
CARPETA=$CARPETA
N_FOTOS=$N
EOF
echo "Listo: $N fotos en $ENTRADA/$CARPETA ($(awk -v b="$BYTES" 'BEGIN{printf "%.1f MB", b/1e6}'))"
echo "Escrito datos/dataset.env"
