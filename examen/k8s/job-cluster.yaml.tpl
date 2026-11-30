# Job indexado para el clúster real (k3s). examen/scripts/correr-job.sh la llena con envsubst.
# Cambios contra kind: imagen pública de GHCR y volumen NFS (PVC) en lugar de hostPath.
apiVersion: batch/v1
kind: Job
metadata:
  name: ${JOB_NAME}
  labels:
    app: bordes
spec:
  completionMode: Indexed          # cada pod recibe JOB_COMPLETION_INDEX = 0 .. completions-1
  completions: ${TAREAS}           # número de tareas (partes del lote); 16 en el barrido
  parallelism: ${PARALELO}         # pods que corren al mismo tiempo: 1, 2, 4 u 8
  backoffLimitPerIndex: 1          # cada índice se reintenta una vez si falla (K8s >= 1.33)
  maxFailedIndexes: 2              # si fallan más de 2 índices, el Job se da por fallido
  # Si un pod se pierde porque su nodo se drena o se apaga (condición DisruptionTarget), no se cuenta como
  # fallo: el controlador crea otro pod con el MISMO índice en un nodo disponible y el Job sigue.
  # Un error del programa (código de salida distinto de 0) sí se cuenta contra backoffLimitPerIndex.
  podFailurePolicy:
    rules:
      - action: Ignore
        onPodConditions:
          - type: DisruptionTarget
  ttlSecondsAfterFinished: 600
  template:
    metadata:
      labels:
        app: bordes
        job: ${JOB_NAME}
    spec:
      restartPolicy: Never         # obligatorio con backoffLimitPerIndex: un reintento es un pod nuevo
      # Reparte los pods entre los 3 workers en lugar de amontonarlos en uno.
      topologySpreadConstraints:
        - maxSkew: 1
          topologyKey: kubernetes.io/hostname
          whenUnsatisfiable: ScheduleAnyway
          labelSelector:
            matchLabels:
              job: ${JOB_NAME}
      containers:
        - name: worker
          image: ${IMAGEN}
          imagePullPolicy: IfNotPresent   # se descarga de GHCR la primera vez en cada nodo
          env:
            - name: TOTAL_TAREAS
              value: "${TAREAS}"
            - name: ESTRATEGIA
              value: "${ESTRATEGIA}"     # block | cyclic | lpt
            - name: ENTRADA
              value: "/data/entrada/${CARPETA}"
            - name: SALIDA
              value: "/data/salida/${CORRIDA}"
            - name: LIMITE
              value: "${LIMITE}"         # 0 = todas las fotos del dataset
            - name: GUARDAR_BORDES
              value: "${GUARDAR_BORDES}"
            - name: FALLAR_INDICE
              value: "${FALLAR_INDICE}"  # -1 = sin fallo provocado
            - name: NODE_NAME
              valueFrom:
                fieldRef:
                  fieldPath: spec.nodeName
            - name: POD_NAME
              valueFrom:
                fieldRef:
                  fieldPath: metadata.name
          resources:
            requests:              # lo que el planificador reserva por pod
              cpu: "${CPU_REQUEST}"
              memory: "512Mi"
            limits:                # tope: un pod no puede usar más de 1 núcleo ni 1 GiB
              cpu: "${CPU_LIMIT}"
              memory: "1Gi"
          volumeMounts:
            - name: datos
              mountPath: /data
      volumes:
        - name: datos
          persistentVolumeClaim:   # PVC NFS ReadWriteMany compartido por todos los nodos
            claimName: datos
