# Volumen compartido por NFS: el líder exporta /srv/datos y todos los pods lo montan en /data.
# ReadWriteMany: muchos pods, en nodos distintos, leen las fotos y escriben resultados a la vez.
apiVersion: v1
kind: PersistentVolume
metadata:
  name: datos-nfs
spec:
  capacity:
    storage: 10Gi
  accessModes: [ReadWriteMany]
  persistentVolumeReclaimPolicy: Retain     # borrar el PV no borra las fotos del líder
  storageClassName: ""                      # PV estático: sin aprovisionador dinámico
  mountOptions: [nfsvers=4.1, hard]
  nfs:
    server: ${NFS_SERVER}                   # IP privada del líder
    path: /srv/datos
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: datos
spec:
  accessModes: [ReadWriteMany]
  storageClassName: ""
  volumeName: datos-nfs                     # se liga a este PV y a ningún otro
  resources:
    requests:
      storage: 10Gi
