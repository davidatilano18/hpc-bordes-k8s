# Guion de demostración en vivo – Equipo 7

**Proyecto:** Detección de bordes por lotes con Jobs indexados en Kubernetes.

## 0. Antes de presentar (10 minutos antes)

**Responsable: David**

Con la laptop conectada a la corriente, abrir Git Bash en la carpeta del repositorio y ejecutar:

```bash
bash scripts/preparar-demo.sh
```

Enciende Docker y los nodos de kind si la laptop se reinició, comprueba que los 4 nodos estén `Ready`, que tengan la imagen y que estén las 5,000 fotos, y borra Jobs anteriores. La demo no necesita internet. Dejar abiertos `resultados/speedup.png` y el reporte en PDF.

**Plan B:** si algo falla en vivo, mostrar la corrida ya guardada: `resultados/demo-pods.txt` (pods por nodo), `resultados/mosaico.png` y `resultados/prueba-fallo/describe-job.txt` (reintento del índice 3).

## 1. Introducción al proyecto 

**Responsable: Daniela**

Nuestro proyecto consiste en procesar imágenes del dataset COCO 2017 mediante técnicas de cómputo paralelo y distribuido. Utilizamos Kubernetes para distribuir el procesamiento entre diferentes nodos y reducir el tiempo de ejecución.

Cada imagen pasa por una conversión a escala de grises, un filtro gaussiano, el filtro Sobel y una umbralización para obtener sus bordes.

## 2. Ejecución de la demostración 
**Responsable: David**

Ejecutar:

```bash
bash scripts/demo.sh
```

En esta demostración se procesan 400 imágenes mediante ocho tareas, con cuatro ejecutándose en paralelo. Kubernetes administra la ejecución de los pods mediante un Job indexado.

## 3. Distribución de los pods 

**Responsable: Leonel**

Ejecutar:

```bash
kubectl get pods -o wide
```

Mostrar la columna NODE para comprobar cómo se distribuyeron los pods entre los tres nodos trabajadores.

Explicar que cada tarea procesa una parte del conjunto de imágenes, permitiendo distribuir la carga de trabajo.

## 4. Visualización del mosaico 

**Responsable: Daniela**

Abrir el archivo `resultados/mosaico.png`.

Mostrar el resultado visual del procesamiento y explicar cómo se identifican los contornos y bordes de las imágenes originales.

## 5. Análisis del rendimiento 

**Responsable: Yael**

Abrir `resultados/speedup.png`.

Durante el experimento completo se procesaron 5,000 imágenes utilizando diferentes estrategias de distribución.

| Estrategia | Tiempo con 1 pod | Tiempo con 8 pods | Speedup |
|---|---:|---:|---:|
| Block | 229.0 s | 41.3 s | 5.54 |
| Cyclic | 212.0 s | 36.0 s | 5.89 |
| LPT | 209.7 s | 36.7 s | 5.72 |

La estrategia Cyclic obtuvo el mayor speedup, con una aceleración de 5.89 veces y una eficiencia aproximada del 74 % (las tres quedan entre 0.69 y 0.74). Por otro lado, LPT presentó el menor desbalance de carga (I = 1.025 con 8 pods). Las diferencias entre estrategias son pequeñas porque las fotos de COCO son muy parecidas entre sí.

La aceleración no alcanza el valor ideal de ocho por dos razones (sección 2.1 del reporte):

- **Costos fijos por pod:** con 1 pod, de los 13.6 s de cada tarea, 3.4 s son arranque del pod y 5.7 s son listar la carpeta; solo 4.4 s son cómputo.
- **Contención en el almacenamiento:** con 8 pods leyendo a la vez la carpeta de Windows a través de Docker Desktop, el cómputo por tarea sube de 4.4 a 8.3 s. No es falta de CPU: la laptop tiene 12 núcleos.

Con 2 pods la eficiencia incluso pasa de 1 (1.14–1.18), así que la ley de Amdahl no describe bien este sistema.

## 6. Conclusión

**Responsable: David**

Los resultados demuestran que el procesamiento paralelo y distribuido permite reducir considerablemente el tiempo de procesamiento de imágenes. También observamos que la estrategia de distribución influye en el rendimiento y el equilibrio de la carga.

Todos los integrantes deberán estar preparados para responder preguntas sobre el funcionamiento, los resultados y las métricas del proyecto.