#!/usr/bin/env bash
# Publica bordes:1.0 en GitHub Container Registry para linux/amd64 y linux/arm64 y la deja pública.
# Requiere: docker con buildx y "gh auth refresh -s write:packages" (token con permiso de paquetes).
# Uso: bash examen/scripts/publicar-imagen.sh
set -euo pipefail
source "$(dirname "$0")/comun.sh"
cd "$RAIZ"
USUARIO_GH=$(gh api user --jq .login)
gh auth token | docker login ghcr.io -u "$USUARIO_GH" --password-stdin
docker buildx inspect multiarq >/dev/null 2>&1 || docker buildx create --name multiarq --use
docker buildx use multiarq
docker buildx build --platform linux/amd64,linux/arm64 -t "ghcr.io/$USUARIO_GH/bordes:1.0" --push app
# Los paquetes nuevos de GHCR nacen privados: se hacen públicos para que los nodos no necesiten credenciales.
gh api -X PATCH "/user/packages/container/bordes" -f visibility=public >/dev/null \
  || echo "Hazlo público a mano: GitHub -> Packages -> bordes -> Package settings -> Change visibility"
docker buildx imagetools inspect "ghcr.io/$USUARIO_GH/bordes:1.0" | tee "$EXAMEN/evidencias/imagen-ghcr.txt"
