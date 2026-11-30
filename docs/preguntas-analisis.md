# Preguntas de análisis — resumen para la demo

Resumen de la sección 4 del [reporte](../reporte/Reporte_HPC_Equipo7_COCO.pdf). Los números vienen del barrido de 36 Jobs (3 estrategias × p ∈ {1, 2, 4, 8} × 3 repeticiones) sobre las 5,000 fotos de COCO 2017 val.

**Contexto rápido:** con 8 pods el lote baja de 210–229 s a 36–41 s → speedup 5.5–5.9, eficiencia 0.69–0.74.

---

## 1. ¿Por qué el mismo número de fotos no garantiza que todos terminen al mismo tiempo?

Porque el costo depende de cada foto **y del momento en que corre el pod**, no solo de cuántas fotos le tocan.

- En block con p = 8 (repetición 1) las 16 tareas tenían 312–313 fotos y 49–53 MB cada una, casi idénticas.
- Aun así, los índices 0–7 tardaron **12.1–12.6 s** de cómputo y los índices 8–15 solo **9.0–10.2 s**.
- Los primeros 8 arrancaron juntos y se pelearon por el disco: fotos normales que suelen tardar ~16 ms llegaron a 157–163 ms (p. ej. `000000228436.jpg`, 163 ms).
- La segunda tanda arrancó escalonada y tuvo menos competencia.

## 2. ¿El tamaño del archivo es un buen estimador del costo?

**Solo en parte.** Sirve para ordenar, no para predecir el tiempo exacto.

- Pearson tamaño–ms: **0.14** (megapíxeles: 0.15). Sale bajo porque 15 fotos (0.3 %) pasaron de 100 ms por picos de lectura, no por su contenido.
- Spearman (por rangos, no le afectan los atípicos): **0.59** tamaño, **0.54** megapíxeles.
- Ordenar de más a menos costosa es justo lo que necesita lpt, así que basta.
- En COCO casi todas miden ~640 px de ancho, los megapíxeles varían poco; el tamaño además refleja la textura de la imagen.

## 3. ¿Qué pasa con E(p) con p = 8? ¿Y sin *limits* de CPU?

- E(8) cae a **≈ 0.71**, pero **no por falta de CPU**: la laptop tiene 12 núcleos lógicos y solo hay 8 pods.
- La causa es la **contención en el almacenamiento compartido**: los 8 pods leen la carpeta de Windows a la vez por la capa de archivos de Docker Desktop. El cómputo por tarea casi se duplica (4.4 → 8.3 s) y el listado sube a 6.6 s.
- Sin límite (cyclic, p = 8, `limits.cpu = 12`): **30 s** y 6.1 s de cómputo por tarea, igual que con límite de 1 CPU (30 s en la 3.ª repetición). El worker es de un solo hilo, el límite no lo frenaba.
- En una máquina con menos de 8 núcleos sí habría sobresuscripción, y quitar los límites empeoraría la competencia.

## 4. ¿Cuánto tiempo se va en arrancar pods y en listar la carpeta?

**Mucho.**

- Del `startTime` del Job a que el primer pod calcula: **5–8 s**.
- Cada pod tarda **3.7–6.6 s** en listar las 5,000 fotos (`list_seconds`).
- Con p = 1, de los **13.6 s** por tarea, **9.1 s** son arranque (3.4 s) + listado (5.7 s); solo 4.4 s son cómputo. **Dos tercios de T(1) no son procesamiento.**
- Mejora: pasarle a cada pod una lista de archivos precalculada en vez de recorrer la carpeta.
- Dato extra: con p = 2 el listado baja a 3.7 s (caché de metadatos compartida), por eso E(2) > 1 (1.14–1.18) y Amdahl da f negativa.

## 5. ¿En qué se parece un Job indexado a un arreglo de Slurm?

**Parecido:**
- Ambos lanzan muchas copias del mismo programa y le dan un índice a cada una para que elija su parte de los datos: `JOB_COMPLETION_INDEX` (K8s) ↔ `SLURM_ARRAY_TASK_ID` (Slurm).
- Ambos limitan cuántas corren a la vez: `parallelism` ↔ sufijo `%N` de `--array`.

**Diferente:**
- **Slurm:** reserva recursos en un clúster HPC compartido, con colas, prioridades y contabilidad por usuario; normalmente sobre un sistema de archivos paralelo.
- **Kubernetes:** corre contenedores, reintenta cada índice de forma declarativa con `backoffLimitPerIndex`, reparte pods con reglas de afinidad/topología y mezcla servicios y lotes en el mismo clúster.
