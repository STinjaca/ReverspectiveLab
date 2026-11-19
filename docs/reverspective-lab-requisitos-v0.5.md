# ReverspectiveLab — Requisitos del release v0.5 ("medir de verdad")

> Documento para que Claude Code implemente en modo auto, con agentes en
> ramas propias. Las convenciones permanentes están en `docs/CLAUDE.md`; las
> de v0.4 siguen vigentes. Este documento define **qué** construir y **cómo
> saber que quedó bien**.

---

## 0. Contexto

Después de v0.4 (tag `v0.4.0`):

- **La interfaz se ve de experimento:** tiene un control por cada hito que
  se hizo. El layout (barra de herramientas, indicador sobre el visor,
  inspector) se queda; el contenido se recorta.
- **Bordes en sierra** al orbitar la malla: el filtro de visibilidad lee un
  solo píxel de la foto de distancia, y el contorno de la cara sale de celdas
  enteras de la rejilla.
- **El piso o la pared tapan la figura** en el cubo, la esfera y la cara. No
  es un bug: con una sola homografía global, D cae en el fondo (que ocupa casi
  toda la foto) y la figura queda detrás de ese plano. Las estrategias por
  objeto e híbrida en 1/z también son homografías, **una por objeto**: con
  eso se puede probar, por ejemplo, mandar el suelo hacia atrás.
- **La pregunta de investigación** compara el θ_max que predice la geometría
  con el θ al que la gente dice que se rompe la ilusión. Faltan dos cosas: el
  medidor solo funciona con la estrategia global, y no hay forma de registrar
  lo que reporta una persona.

**Decisiones de Santiago (19 nov):**
- "Pieza (foto)" sale de la interfaz y queda documentada en la bitácora. El
  código se conserva (lo usan las autopruebas) y se puede abrir con
  `--vista pieza`.
- Orden: R24 → R25 → R26 → R27, más R28 (seguir la cabeza). Hay tiempo.
- El registro del experimento es un `.txt` que Santiago puede editar a mano.

**Fuera de alcance:** otras familias de funciones G0 → G1 (v0.6), el casco o
VR, el aval de ética del estudio, push y tag.

---

## 1. Demo esperada

1. La app abre con el inspector en tres secciones: **Inversión**
   (estrategia y `s`), **Medidor** y **Capas** (4). La barra tiene Escena /
   Pieza.
2. Orbitando la malla del cubo, la esfera o la cara, los bordes donde un
   objeto tapa a otro son suaves, no escalonados.
3. Con estrategia **Por objeto** o **Híbrida** la malla cambia (cada objeto
   con su homografía) y el medidor sigue funcionando.
4. **Seguir cabeza** (webcam): al mover la cabeza frente a la pantalla, el
   visor orbita con ella.
5. Ventana **Experimento**: Santiago se mueve hasta que la ilusión se rompe,
   presiona una tecla y queda una fila en `respuestas.txt` con su θ y el θ_max
   predicho al lado.

---

## 2. Reglas de trabajo

Las de v0.4 §2, con estas:
- Ramas: `feat/r24-recorte`, `feat/r25-bordes`, `feat/r26-homografia-por-objeto`,
  `feat/r27-experimento`, `feat/r28-cabeza`. Los agentes trabajan en un
  worktree propio, hacen commits en su rama y **no** integran a `main`: lo
  hace la sesión principal con `git merge --no-ff`.
- Trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Cada hito: `swift test` y `xcodebuild` (Debug y Release) sin errores ni
  advertencias, autoprueba en ✓ en las seis escenas.
- Abrir la app solo lo necesario para verificar, y cerrarla después (Santiago
  puede estar usando la máquina).
- Una entrada en `docs/BITACORA.md` por hito, en la misma rama.

---

## 3. Hitos

### R24 — Recortar la interfaz · **Must**

| Hoy | Queda |
|---|---|
| Vista: Escena / Pieza (foto) / Pieza (malla) | **Escena / Pieza** (la pieza es la malla). `--vista pieza` abre la de la foto |
| 7 capas de debug | **4:** G0 · G1 y sus fugas · Planos (pivote, infinito y fuga) · Rayos de C (líneas de visión y correspondencias) |
| Corrección q, Solo lo que ve C, Mipmaps en la foto | Solo argumentos: `--sin-correccion-q`, `--sin-visibilidad`, `--sin-mipmaps` |
| Paredes (resaltar, τ, traseras), estrategia y s_orden de la foto | Fuera del panel |
| Giro e inclinación del pivote | Fuera hasta v0.6 (las otras funciones G0 → G1) |
| Diagnóstico (pivotes, %, autoprueba) | Menú **Ayuda → Autoprueba…**, en una ventana aparte |

- R24.1 El inspector queda en tres secciones: Inversión (`s`; la estrategia
  llega con R26), Medidor y Capas.
- R24.2 La curva del medidor: barrido de 1° en 1° (el panel y la consola dan
  el mismo θ_max), la etiqueta "30" visible y, si se puede, sin el aviso de
  Charts en la consola (R21.3).
- R24.3 La bitácora explica qué salió de la interfaz y cómo volver a verlo.

### R25 — Bordes limpios · **Must**

- R25.1 **Visibilidad suave:** `fs_malla` compara con los 3×3 píxeles vecinos
  de la foto de distancia (como el PCF de las sombras) y saca la fracción
  visible. Esa fracción va como cobertura con el MSAA que ya existe
  (*alpha-to-coverage*). El borde deja de ser una escalera de píxeles de la
  foto.
- R25.2 **El contorno de la cara:** el relieve se arma sobre una rejilla
  polar (radio × ángulo) en vez de recortar celdas de una rejilla cuadrada:
  el borde es un óvalo.
- R25.3 Antes y después, en las mismas poses, guardados en `docs/img/` (cubo,
  esfera y cara orbitados 20°).
- R25.4 Las autopruebas siguen en ✓ (la malla desde C sigue por debajo de
  3/255).

### R26 — Una homografía por objeto · **Must**

**Por qué.** En 1/z, la fórmula general de R7 para el objeto b es afín en
w = 1/z:

    w' = A_b − s·w,   A_b = W + (W − w_b)·s_orden + w_b·s

Eso es una homografía con `ℓ_b = A_b·adelante` y `m = −s`: cada objeto
tiene la suya. La global (`s_orden = s`) da la misma para todos.

- R26.1 Núcleo: construir la homografía de un objeto a partir de
  `ParametrosInversion` y `Pivotes` (en z). Pruebas: coincide con
  `invertir()` en 1/z para las tres estrategias; la global coincide con
  `Homografia(camara:distancia:s:)`.
- R26.2 La malla dibuja cada objeto con su matriz.
- R26.3 **Estrategia** en la sección Inversión del inspector (Global / Por
  objeto / Híbrida, y `s_orden` cuando es híbrida).
- R26.4 El medidor usa la pareja X → X' de cada muestra (la homografía de su
  objeto), no una sola H. Las guías también.
- R26.5 Experimento de Santiago: una forma de elegir a mano el `s` de un
  objeto (por ejemplo, el suelo hacia atrás). Puede ser un argumento
  (`--s-objeto piso=-1`) si en el panel sobra.

### R27 — Experimento: registrar lo que reporta una persona · **Must**

- R27.1 **Archivo** `respuestas.txt`, texto plano separado por tabuladores,
  editable a mano. Líneas que empiezan con `#` son comentarios. Columnas:

  | Columna | Ejemplo | Qué es |
  |---|---|---|
  | `fecha` | `2026-11-20T10:31:05` | ISO 8601, hora local |
  | `observador` | `santi` | un alias, nunca el nombre completo |
  | `escena` | `pasillo` | el caso de `CatalogoEscenas` |
  | `estrategia` | `global` | `global`, `porObjeto` o `hibrida` |
  | `s` | `1.00` | |
  | `ojos` | `uno` | `uno` o `dos` |
  | `fuente` | `cabeza` | `cabeza` (webcam), `orbita` (trackpad) o `manual` |
  | `theta_ruptura` | `9.5` | grados con signo: donde la persona dijo que se rompió |
  | `theta_max_predicho` | `7` | del medidor, con el umbral actual, del mismo lado |
  | `error_predicho` | `1.31` | el error del medidor en `theta_ruptura`, en grados |
  | `umbral` | `1.0` | |
  | `notas` | `se notó la pared` | texto libre |

  Una fila escrita a mano puede dejar las tres columnas de predicción con `-`.
- R27.2 Ventana **Experimento** (menú Ventana o ⌘E), aparte del inspector:
  observador, ojos, notas, el último registro y un botón grande **Registrar
  ruptura** (atajo: barra espaciadora). Registrar agrega la fila con el θ
  actual y las predicciones.
- R27.3 El archivo vive en la carpeta de documentos de la app; la ventana
  tiene "Abrir en el editor" y "Mostrar en Finder", y la ruta completa
  visible para copiarla.
- R27.4 Núcleo: leer y escribir el formato, con pruebas (ida y vuelta,
  comentarios, columnas vacías con `-`, filas mal formadas que se reportan
  sin perder las demás).
- R27.5 Para el contraste: con el archivo, la sesión de Claude calcula
  `theta_ruptura` contra `theta_max_predicho` por escena y estrategia. Si
  faltan predicciones (filas manuales), una forma de completarlas: el menú
  "Experimento → Completar predicciones" las llena para la escena abierta.

### R28 — Seguir la cabeza del observador · **Must** (webcam) / fuera (casco)

- R28.1 `Input/SeguidorCabeza.swift`: AVFoundation (cámara) + Vision
  (rectángulo de la cara), sin dependencias externas. Permiso de cámara
  (`NSCameraUsageDescription` y el entitlement de cámara del sandbox).
- R28.2 Núcleo (`Core/PoseCabeza.swift`, probado): del rectángulo de la cara a
  la posición de la cabeza (distancia por el ancho de la cara, ~14 cm, y la
  apertura de la webcam) y de ahí a θ y φ respecto a la pantalla. Un filtro
  One-Euro para suavizar sin retraso notable.
- R28.3 Botón **Seguir cabeza** en la barra (con atajo). Encendido: el visor
  orbita con la cabeza (θ del visor = θ de la cabeza). **Centrar** toma la
  posición actual como θ = 0.
- R28.4 Si no hay cámara o se niega el permiso, el botón lo dice y la app
  sigue funcionando con el trackpad.
- R28.5 Con R27: la fuente de la fila es `cabeza` cuando el seguidor está
  encendido.
- R28.6 El casco (VR) queda documentado como trabajo futuro, con la nota de
  que la visión estéreo tiende a romper la ilusión de cerca (comparar con un
  ojo y con dos).

---

## 4. Trampas conocidas

| Trampa | Síntoma | Qué hacer |
|---|---|---|
| PCF sin alpha-to-coverage | Bordes transparentes o con halo | La fracción va a la cobertura de MSAA, no a la mezcla alfa |
| La rejilla polar con un vértice repetido en el centro | Normales NaN en la punta | Un abanico de triángulos en el centro |
| Homografía por objeto con q ≤ 0 | Un objeto se va al infinito | `clip_distance` por objeto, como en R17 |
| Medidor con una sola H en estrategias por objeto | θ' y error de otra pieza | Parejas X → X' por muestra |
| Escribir fuera del contenedor del sandbox | Error de permisos | Usar la carpeta de documentos de la app |
| Cámara sin permiso | Botón muerto | Avisar y seguir sin la cámara |
| θ de la cabeza con la webcam arriba de la pantalla | Un sesgo en φ | Centrar (calibrar) al empezar |
