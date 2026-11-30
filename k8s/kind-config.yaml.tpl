# Clúster kind: 1 control-plane + 3 workers.
# La carpeta datos/ del repositorio (${DATOS_HOST}) se monta en /data de los tres workers,
# así todos los pods ven las mismas fotos en /data/entrada y escriben en /data/salida.
# scripts/crear-cluster.sh sustituye ${DATOS_HOST} con envsubst.
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: bordes
nodes:
  - role: control-plane
  - role: worker
    extraMounts:
      - hostPath: ${DATOS_HOST}
        containerPath: /data
  - role: worker
    extraMounts:
      - hostPath: ${DATOS_HOST}
        containerPath: /data
  - role: worker
    extraMounts:
      - hostPath: ${DATOS_HOST}
        containerPath: /data
