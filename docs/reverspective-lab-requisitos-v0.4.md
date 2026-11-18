# ReverspectiveLab — Requisitos del release v0.4 ("G0 → G1")

> Documento para que Claude Code implemente en modo auto. Las convenciones
> permanentes están en `docs/CLAUDE.md`; las de v0.2 (§3 y §8) y v0.3 (§3)
> siguen vigentes. Este documento define **qué** construir y **cómo saber
> que quedó bien**.

---

## 0. Contexto

**Qué dijo el profesor después de la demo de v0.3.** La versión con textura
funciona. Siguientes pasos:

1. Probar con otras geometrías, no solo el pasillo.
2. Si la ilusión depende de las líneas de la textura, la foto pegada necesita
   **mipmaps**.
3. Hoy construimos funciones de textura `T0() → T1()`: se toma una foto
   desde C y se pega sobre la geometría nueva. Probar lo mismo con la
   **geometría**, `G0() → G1()`: una función que transforme la malla y que,
   aplicada de forma continua, mantenga la ilusión.
4. Verla en unas gafas (fuera de alcance de v0.4; ver §7).
5. Leer un libro con siglas que tienen una S. El candidato más probable es
   **SAR** (*Spatial Augmented Reality*, Bimber y Raskar, 2005): justo trata
   de tomar una imagen desde un punto de vista y llevarla sobre otra
   geometría (render en dos pasadas, texturas proyectivas). Hay que
   confirmarlo con el profesor.

**La idea central de v0.4.** La inversión en 1/z con estrategia global es una
**homografía 3D**: una sola matriz 4×4 que deja fijo cada rayo que sale de C.
Con `Y = X − C`:

    X' = C + Y / q,   q = ℓ·Y + m,   ℓ = (1 + s)·n,   m = −s

donde `n·Y = 1` es el **plano pivote** (frontal a distancia D: `n = adelante/D`).
Comprobación: con el pivote frontal, `1/z' = (1+s)/D − s/z`, que es la fórmula
de R14 con `W = 1/D`.

Consecuencias:
- **G0 → G1 continuo:** `s` de −1 (identidad: la escena) a 0 (todo aplastado
  en el plano pivote: un cuadro) a 1 (la reverspectiva). Cada paso intermedio
  es una homografía que fija los rayos de C, así que desde C la imagen nunca
  cambia.
- **Se puede aplicar a la malla original** en el vertex shader. Se conservan
  las UV y las texturas con mipmaps, y la resolución no depende de la foto.
- **Puntos de fuga físicos:** la dirección `(d, 0)` va a `C + d/(ℓ·d)`, un
  punto a distancia finita. Todo el plano del infinito cae en `n·Y = 1/(1+s)`,
  y el plano `n·Y = s/(1+s)` se va al infinito.
- **Textura:** H no reparte igual el interior de los triángulos. Hay que
  interpolar `atributo/q` y `1/q`, y dividir en el fragment shader.
- **Visibilidad:** H invierte el orden a lo largo de cada rayo. Solo se puede
  transformar lo que **ve C**. Se resuelve por fragmento comparando con la
  foto de distancia, como un *shadow map* desde C.

Un artefacto web acompaña este release:
<https://claude.ai/artifact/ELaTJZqCt9jnD8L9SRK6p4> (el mismo laboratorio en
WebGL, con las cinco geometrías).

**Fuera de alcance:** gafas, VR o estéreo; inversión por objeto o híbrida en
el modo malla (son homografías por pedazos); cambiar de escena en vivo; push.

---

## 1. Demo esperada

1. La app arranca en el pasillo. En **Vista** hay tres opciones: Escena,
   Pieza (foto) y **Pieza (malla)**.
2. Pieza (malla) + Ir a C: idéntica a la escena. El slider `s` va de −1 a 1 y,
   desde C, nada cambia mientras se mueve.
3. Orbitando: con `s = 1` aparece la pirámide de Hughes, ahora con las
   texturas originales (nítidas, con mipmaps).
4. **Modo debug:** aristas de G0 (fantasma) y G1, líneas de visión desde C,
   puntos de fuga físicos con las aristas prolongadas, plano pivote y planos
   del infinito y de fuga.
5. **Medidor de ilusión** en el panel: θ, θ′ (giro aparente), error de
   ilusión en grados y θ_max predicho.
6. Con `--escena cubo|calle|esfera|cara` arrancan las geometrías nuevas, y
   todo lo anterior funciona en ellas.
7. En Pieza (foto), un interruptor de mipmaps muestra la diferencia en el piso.

---

## 2. Reglas de trabajo

Las de v0.3 §2, con estos cambios:
- Ramas: `feat/r16-homografia`, `feat/r17-malla`, `feat/r18-debug`,
  `feat/r19-mipmaps-foto`, `feat/r20-escenas`, `feat/r21-medidor`,
  `feat/r22-cierre`.
- Trailer de los commits: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Cada hito: `swift test` y `xcodebuild … build` en verde antes del merge.
- Sin push y sin tag.

---

## 3. Hitos

### R16 — La homografía en el núcleo · **Must**

- R16.1 `Core/Homografia.swift`: `PlanoPivote` (punto y normal), `Homografia`
  (centro C, `ℓ`, `m`, `s`), `aplicar`, `q`, `matriz` (4×4 en el mundo:
  `T(C)·H·T(−C)`), `fugaFisica(direccion:)`, y los planos del infinito y de
  fuga.
- R16.2 Constructor frontal desde la cámara C, D y `s`, con giro e
  inclinación opcionales del plano pivote.
- R16.3 Pruebas: cada punto sigue en su rayo; `s = −1` es la identidad;
  `s = 1` es una involución (`H∘H = id`); coincide con `invertirProfundidad`
  global; los planos siguen siendo planos (también con el pivote inclinado);
  el plano pivote queda fijo; `s = 0` aplasta todo en el pivote; una
  dirección lejana tiende a `fugaFisica`; `matriz` da lo mismo que `aplicar`.

### R17 — Vista "Pieza (malla)" · **Must**

- R17.1 `ModoVista.malla`. Pipeline nuevo `vs_malla` + `fs_malla`.
- R17.2 `vs_malla` aplica `H` a la posición del mundo y entrega la posición
  **homogénea** `vistaProyeccion · H·X`, sin dividir por q, con un
  `clip_distance = q`. (Primero se pidió dividir e interpolar `atributo/q`;
  ver la desviación en la bitácora.)
- R17.3 `fs_malla` recibe los atributos de G0 ya bien interpolados
  (interruptor **Corrección q**: apagado divide por q y muestra la
  deformación). Sombrea con `sombrear` en G0 con la cámara C: la luz queda
  "pintada", igual que en la foto.
- R17.4 **Visibilidad desde C por fragmento:** proyecta el punto de G0 en la
  foto y descarta si su distancia a C supera la de la foto (margen relativo),
  si cae fuera de la foto, o si `1/q ≤ 0`.
- R17.5 Slider `s` de −1 a 1 (también vale para Pieza (foto): con `s = −1` la
  fórmula general da la identidad en los dos espacios).
- R17.6 Autoprueba: Pieza (malla) desde C con `s = 1` = foto de color (misma
  tolerancia que R4.5).

### R18 — Modo debug · **Must**

- R18.1 Cada escena declara **aristas** (segmentos de G0) y **familias de
  direcciones** paralelas.
- R18.2 `Rendering/Lineas.swift`: dibuja segmentos de colores (pipeline de
  líneas, sin prueba de profundidad), a partir de un arreglo que arma la CPU.
- R18.3 Capas, cada una con su interruptor en el panel: fantasma de G0,
  aristas de G1, líneas de visión desde C, correspondencias `p₀ → p₁`, puntos
  de fuga físicos (cruces) con las aristas prolongadas hasta ellos, plano
  pivote (rejilla) y planos del infinito y de fuga.
- R18.4 La lista de capas es una tabla (un caso por capa), no una cadena de
  `if`.

### R19 — Mipmaps en la foto de color · **Should**

- R19.1 `fotos.color` con mipmaps; se generan con un blit después de tomar
  las fotos.
- R19.2 `fs_pieza` elige entre un sampler con mipmaps y uno sin ellos según un
  interruptor del panel (`PiezaUniforms` cambia en los dos lados en el mismo
  commit).

### R20 — Geometrías nuevas · **Must**

- R20.1 Escenas `cubo` (caja vista de esquina), `calle` (edificios con
  oclusión), `esfera` (cuádrica sobre un piso, con pared) y `cara` (relieve
  de una cara: la ilusión de la cara hueca). Cada una en su archivo, con las
  medidas y los valores esperados en el encabezado.
- R20.2 Texturas procedurales generadas en código (sin descargar archivos).
- R20.3 Cada escena con `chequeosEsperados` y `z_min > 0.6·D`, medido.
- R20.4 Una malla de relieve propia (`MallaRelieve`) para la cara, en el
  formato de `VerticeEscena`.

### R21 — Medidor de ilusión · **Must**

**La idea.** Ver G1 desde el visor V es ver G0 con la cámara `P′ = P_V·H`. Si
existe un observador **rígido**, con el ojo de verdad, que ve esa misma
imagen de G0, la escena se percibe coherente. Se busca con PnP
(Gauss-Newton sobre giro y posición): su posición es C′ y el residuo es el
**error de ilusión**.

- R21.1 `Core/MedidorIlusion.swift`: `medir(homografia:muestras:camaraC:p:theta:)`
  → θ′, error en píxeles y en grados de ángulo visual, C′. Más `barrido` y
  `thetaMax(umbral:)`.
- R21.2 Pruebas: con `s = −1` el error es 0 y θ′ = θ; en θ = 0 el error es 0;
  con `s = 1` en el pasillo, θ′ tiene signo contrario a θ y el error crece con
  |θ|; con `s` menor, el error baja.
- R21.3 En el panel: θ′, θ′/θ, error y θ_max para un umbral elegible.
- R21.4 La bitácora lleva la tabla de θ_max predicho por escena (umbral 1°).

### R22 — Cierre · **Must**

- R22.1 Bitácora: una entrada por hito, las desviaciones y la demo de v0.4.
- R22.2 README: el modo malla, el modo debug, las escenas nuevas y el medidor.

---

## 4. Trampas conocidas

| Trampa | Síntoma | Qué hacer |
|---|---|---|
| Dividir por q en el vertex shader | Textura torcida; triángulos que cruzan el infinito desaparecen | Entregar la posición homogénea `VP·H·X` |
| Transformar la geometría oculta | Caras de atrás que tapan la pieza | Probar contra la foto de distancia (R17.4) |
| `q ≤ 0` (más cerca que el plano de fuga) | Triángulos que cruzan el infinito | `clip_distance = q` con la posición homogénea |
| Cámara con `det = −1` en el medidor | Todos los puntos "detrás" de C′ | Convención de visión: x derecha, y abajo, z adelante |
| La pose inicial de RQ como respuesta | Error enorme por un punto principal corrido | Refinar la pose con Gauss-Newton |
