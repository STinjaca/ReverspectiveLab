# ReverspectiveLab — Requisitos del release v0.6 ("oclusión y huecos")

> **Nota de adaptación (Claude Code, 1 dic 2026).** Santiago escribió este
> documento como "v0.4" sobre la base de v0.3 (la pieza como rejilla con la
> foto pegada, `fs_pieza`). Mientras tanto v0.4 fue "G0 → G1" y v0.5 cambió
> la pieza a la **malla G1** (`vs_malla` / `fs_malla`). El documento se
> implementa como **v0.6**, sobre la malla, con esta correspondencia:
>
> | Este documento | Se implementó como | Diferencia |
> |---|---|---|
> | R16 escena piso + cubo | — | `cubo` (v0.4) ya es un piso con un cubo encima; no se creó otra |
> | R17 oclusión original | **R30** | Sobre la malla: `fs_malla_original` escribe la distancia de G0 a C. Sin `dOriginal` por vértice (la malla ya trae G0) |
> | R18 ver huecos | **R31** | En la malla no hay paredes estiradas: lo que C no ve se descarta y queda el fondo. Hueco = donde hay pieza pero nada visible encima |
> | R19 capas por objeto | **R32** | Una foto de distancia por objeto, solo para la visibilidad; el color sale de las texturas de la malla |
> | R20 cierre | **R33** | Igual |
>
> Las ramas siguen la numeración nueva (`feat/r30-…`). El trailer de los
> commits sigue el del repo (`Co-Authored-By: Claude Opus 5.5 …`). Cada
> diferencia queda en la bitácora, en "Desviaciones → v0.6". El texto de
> abajo es el original, sin cambios.

---

> Documento para que Claude Code implemente. Léelo completo antes de empezar.
> Autor del proyecto: Santiago (curso Computación Visual Interactiva, Uniandes).
> Las convenciones permanentes están en `CLAUDE.md`. Siguen vigentes las
> secciones 3 y 8 de los requisitos v0.2 y la sección 3 de los v0.3. Este
> documento define **qué** construir en v0.4 y **cómo saber que quedó bien**.

---

## 0. Contexto

**Por qué este release.** El profesor pidió "meter objetos siguiendo la
oclusión": una escena con un objeto sobre un piso, invertida, y que se vea bien.
Con la escena más simple (un piso con un cubo encima) aparecen dos problemas:

1. **Oclusión.** Al invertir, lo lejano (el piso) queda más cerca del observador
   que lo cercano (el cubo). Visto desde otro ángulo, el piso puede tapar al
   cubo. Eso es lo que haría una pieza física real, pero para pantalla o
   videojuego se quiere que el cubo siempre gane.
2. **Huecos.** Cuando el observador se mueve, se ven zonas que C nunca vio (el
   piso detrás del cubo). La rejilla tiene un vértice por píxel, así que ahí no
   hay información. Hoy esas zonas se tapan con paredes estiradas.

**Idea de solución (de Santiago).** Usar la profundidad **original** (la
distancia `d` de la foto) como valor de profundidad al dibujar la pieza, en vez
de la profundidad real de la pieza invertida. Así el z-buffer ordena igual que
la escena original y el cubo tapa al piso aunque la geometría esté al revés.

**Orden de trabajo acordado:**
1. Escena nueva (piso + cubo) y toggle de oclusión.
2. Ver los huecos en magenta, para medir el problema antes de arreglarlo.
3. Capas por objeto, para rellenar los huecos con geometría real.

**Importante, cabo suelto matemático.** La inversión **reordena** la profundidad.
Si se agrega una capa oculta (el piso debajo del cubo), en la pieza física esa
capa queda **más cerca de C** que el cubo sobre el mismo rayo, y desde C taparía
al cubo. Por eso las capas ocultas **solo se dibujan con oclusión "original"**
(R19.4). Con oclusión física se dibuja solo la rejilla combinada, como hasta
ahora. Una pieza que se pueda construir no puede contener superficies ocultas.

**Fuera de alcance:** cargar escenas USDZ/OBJ arbitrarias, superficies
convexas y la cara (investigación de Santiago, ver §6), compute shaders,
estudio con personas, push.

---

## 1. Demo esperada (prueba de aceptación final)

1. Abre la app con la escena **piso + cubo** (por defecto en este release). Miniaturas de color, distancia e ID.
2. "Pieza invertida" + "Ir a C": se ve idéntica a la escena original.
3. Oclusión **física**, orbitando: el piso tapa parte del cubo (efecto de una pieza real).
4. Oclusión **original**: el cubo siempre se ve completo y por delante del piso. θ y % de paredes no cambian al alternar (son geometría, no dibujo).
5. **Ver huecos**: las paredes estiradas se pintan de magenta sólido. Se ve cuánto crece el hueco con θ. Botón "Medir huecos" da un porcentaje.
6. **Capas por objeto** (solo con oclusión original): el piso detrás del cubo aparece completo y los huecos magenta se reducen. Desde C, la pieza sigue idéntica a la escena.

---

## 2. Reglas de trabajo para Claude Code

1. **Verifica el punto de partida:** `main` debe contener R10–R15 (v0.3). Si falta algo, avísale a Santiago antes de seguir.
2. **Ramas:** una por hito, desde `main` actualizado: `feat/r16-escena-piso-cubo`, `feat/r17-oclusion-original`, `feat/r18-ver-huecos`, `feat/r19-capas`, `feat/r20-cierre`. Al cumplir los criterios: `git merge --no-ff` a `main` y se borra la rama. Nunca commits directos en `main`.
3. **Commits atómicos con coautoría**, mensajes en inglés e imperativo. Todos terminan con el trailer `Co-Authored-By: Claude <noreply@anthropic.com>`. No cambies `git config`.
4. **Verificación en cada hito**, cada comando por separado y cortando en el primer fallo:
   - `xcodebuild -project ReverspectiveLab.xcodeproj -scheme ReverspectiveLab -destination 'platform=macOS' build`
   - `swift test`
   - Correr en Debug: autopruebas en ✓ y sin errores de Metal API/GPU Validation.
5. **Sin dependencias externas.** Solo Swift, SwiftUI, Metal, MetalKit, ModelIO y simd.
6. **Código didáctico:** nombres del dominio en español, doc comments (`///`) que expliquen el porqué, sin abstracciones "por si acaso".
7. **Si algo de este documento resulta incorrecto**, no lo fuerces: mide, corrige, deja el porqué en el commit y anótalo en "Desviaciones" (bitácora).
8. **Lo que no se toca:** el comportamiento por defecto de v0.3 (oclusión física, una sola rejilla) debe seguir idéntico cuando los toggles nuevos están apagados. Los números de las autopruebas existentes no cambian.
9. **No hagas push ni crees el tag.** Deja escrito el comando del tag (§5).

---

## 3. Convenciones nuevas

| Concepto | Definición |
|---|---|
| **Oclusión física** | La profundidad que escribe la pieza es la real, la de la geometría invertida. Es lo de v0.3 |
| **Oclusión original** | `fs_pieza` escribe como profundidad la distancia `d` original del vértice (interpolada), normalizada. Menor `d` gana |
| **Profundidad normalizada** | `prof = 0.001 + 0.998 · saturate((d − dMin)/(dMax − dMin))`. `dMin`/`dMax` se calculan sobre los píxeles válidos de **todas** las capas. Es monótona: más cerca de C, menor valor |
| **Capa** | Una foto (color, distancia, ID) tomada con **un solo objeto** visible, más su rejilla. La capa 0 es la **combinada** (la foto de siempre). Las capas por objeto muestran el objeto completo, incluida la parte que otro objeto tapa desde C |
| **Pivotes** | Siempre se calculan sobre la foto **combinada** (píxeles visibles). Así la geometría visible es idéntica con o sin capas, y las capas solo agregan lo oculto |
| **Hueco** | Zona de la pantalla que la pieza cubre solo con paredes estiradas (o con nada), porque C no vio esa superficie |

---

## 4. Hitos

### R16 — Escena piso + cubo · **Must**

**Objetivo:** una escena nueva y mínima para probar la oclusión.

- R16.1 Agrega `case pisoCubo` a `CatalogoEscenas` con su `crear(device:)` y sus `chequeosEsperados`. Es un caso más de la tabla, no un `if`.
- R16.2 `Scene/EscenaPisoCubo.swift`: piso texturizado (baldosa, ID 1) y un cubo de lado 1 apoyado sobre el piso, en el centro de la foto (ID 2, textura de caja o ladrillo ya disponible en `Recursos/Texturas`). Cada objeto es una sola malla.
- R16.3 Cámara C **elevada, mirando hacia abajo**, de modo que el piso llene la foto (ID 0 ≈ 0 %) y el cubo ocupe más o menos 15–25 % del área. Elige las medidas y documenta en el encabezado del archivo los valores **medidos**: posición de C, `D`, `z_min`, `d_min`, `d_max` y el % de píxeles del cubo. Que además cumpla `z_min > 0.6·D` (así el espacio 1/z de v0.3 también sirve en esta escena).
- R16.4 `--escena pisoCubo` selecciona la escena. **Por defecto en este release: `pisoCubo`.** Las escenas `prueba` y `pasillo` siguen disponibles con su argumento.
- R16.5 `chequeosEsperados` de la escena: el píxel central tiene ID 2 y distancia conocida (±0.01), la fila N−1 tiene ID 1, y ningún píxel de fondo.

Aceptación: la escena se ve bien en la miniatura "Color"; autopruebas en ✓ en las tres escenas.

---

### R17 — Oclusión original / física · **Must**

**Objetivo:** el toggle de oclusión.

- R17.1 En `Core/`: función pura `profundidadNormalizada(d:dMin:dMax:)` según la tabla de §3, con pruebas: monótona creciente en `d`, siempre dentro de (0, 1), `dMin → 0.001`, `dMax → 0.999`.
- R17.2 `Pieza`: el buffer **estático** agrega `dOriginal: Float` por vértice (la `d` de la foto). No cambia mientras no cambien las fotos. Revisa `MTLVertexDescriptor` y strides con `MemoryLayout`.
- R17.3 Uniforms de la pieza: `dMin`, `dMax` (de los válidos) y `oclusionOriginal: uint`. Cambia Swift y Metal **en el mismo commit** y revisa `MemoryLayout<…>.stride`.
- R17.4 `fs_pieza` devuelve una struct con `[[color(0)]]` y `[[depth(any)]]`. Si `oclusionOriginal`, escribe `profundidadNormalizada(dOriginal)`. Si no, escribe `in.position.z` (la profundidad que ya tenía), para que el modo físico quede idéntico a v0.3. Mantén el `discard_fragment()` de los vértices no válidos.
- R17.5 El `MTLDepthStencilDescriptor` sigue en `.less` con escritura de profundidad activa. Verifica que el visor tiene attachment de profundidad y que funciona con MSAA 4× (R9.2 de v0.2).
- R17.6 Panel, sección Vista (solo en "Pieza invertida"): selector "Oclusión: Física / Original". Cambiarlo **no** marca la pieza como sucia (no cambia posiciones).
- R17.7 Autoprueba nueva (DEBUG): desde C, la pieza en modo **original** coincide con `fotos.color` (diferencia media absoluta < 3/255), igual que R4.5.
- R17.8 Anota en la bitácora una observación, no un criterio: con oclusión original, los triángulos pared entre objetos interpolan `d` entre el lejano y el cercano, así que su profundidad queda intermedia. Describe qué se ve.

Aceptación: pasos 3 y 4 de la demo. Con el toggle en "Física" todo es idéntico a v0.3.

---

### R18 — Ver huecos · **Must (R18.1–R18.2), Should (R18.3)**

**Objetivo:** hacer visible y medible el problema antes de arreglarlo.

- R18.1 Toggle **"Ver huecos"**: las paredes (R6.1, mismo cálculo y misma marca interpolada "toca una pared") se pintan de **magenta sólido** `(1, 0, 1)`, sin mezclar con la textura. Es distinto del tinte rojo de "Resaltar paredes"; si los dos están activos, gana el magenta. Documenta que es aproximado en los bordes.
- R18.2 Con "Ver huecos" activo, el color de fondo del visor es un gris oscuro distinto del negro de las miniaturas, para no confundirlo con zonas sin geometría.
- R18.3 Botón **"Medir huecos"**: dibuja el visor (misma cámara, misma configuración) en una textura fuera de pantalla de 512×512 sin MSAA, la lee en la CPU y calcula `% magenta = magenta / (píxeles distintos del fondo)`. Lo muestra en el panel junto a θ. Es una medición puntual, no en cada frame.
- R18.4 La medición se hace con la geometría actual (capas incluidas si R19 está activo), para poder comparar con y sin capas a igual θ.

Aceptación: al orbitar, el magenta aparece alrededor del cubo y crece con θ. El valor de "Medir huecos" crece con θ.

---

### R19 — Capas por objeto · **Should**

**Objetivo:** rellenar los huecos con geometría real: el piso completo, incluso debajo del cubo.

- R19.1 `PasadaFotos` (vía `dibujarObjetos(...)`, R11.7 de v0.3) acepta un filtro opcional de ID de objeto: dibuja solo ese objeto. Se toman las fotos una vez por objeto, al iniciar, con `waitUntilCompleted()` como en R1.
- R19.2 Una capa por objeto de la escena activa, más la combinada. Cada capa tiene su `FotosC` y su `Pieza` (rejilla, UV, `dOriginal`, válido). La estrategia, `s` y el espacio de inversión se aplican a **todas** las capas con los **pivotes de la combinada** (§3). Así, para el mismo `d`, el `d'` es el mismo en cualquier capa.
- R19.3 Los píxeles de una capa son válidos si el ID de **esa** foto de capa es distinto de 0. El resto se descarta como siempre.
- R19.4 Toggle **"Capas por objeto"** en el panel. Solo habilitado con oclusión **original** (por el reordenamiento explicado en §0). Con oclusión física se dibuja únicamente la combinada. Si el usuario vuelve a "Física", el toggle se apaga y se explica con un texto breve en el panel.
- R19.5 Cada capa se dibuja con su propia textura de color. En modo original, el z-buffer decide: donde el cubo y el piso oculto comparten rayo, gana el cubo (menor `d`).
- R19.6 `Paredes.calcular` y el porcentaje de paredes del panel se siguen calculando **solo sobre la combinada**, para que sea comparable con v0.2 y v0.3. Las capas solo afectan el dibujo y la medición de huecos.
- R19.7 Autopruebas (DEBUG): desde C, con capas activas y oclusión original, la pieza coincide con `fotos.color` (diferencia media < 3/255). Que la capa oculta no se filtre sobre el cubo.
- R19.8 Registra en la bitácora el costo: memoria extra de las capas y tiempo de `tomarFotos` y de recalcular la pieza con N = 1024 (R9.1). Si recalcular supera 150 ms, haz las posiciones de las capas en un hilo secundario o baja `N` a 768 y anótalo.
- R19.9 Limitación conocida, a documentar: el cubo solo tiene las caras que C ve; sus caras laterales y trasera siguen siendo huecos o paredes. Las capas rellenan lo que tapa un objeto, no lo que ningún rayo de C toca.

Aceptación: paso 6 de la demo. "Medir huecos" con capas es menor que sin capas a igual θ y es igual a v0.3 desde C.

---

### R20 — Cierre · **Must**

- R20.1 `docs/BITACORA.md`: una entrada por hito (R16–R19), con conceptos nuevos de Metal/Swift explicados (por ejemplo `[[depth(any)]]`, por qué escribir profundidad desactiva el early-z, escritura de varias capas) y una sección "Desviaciones" al día.
- R20.2 Si existe `docs/literate/`, agrega al `.tex` un capítulo corto sobre oclusión original y capas, con el argumento de por qué las capas ocultas no pueden existir en una pieza física. Cita el código con los marcadores `lp>` / `lp<` como en v0.3.
- R20.3 README: la escena piso + cubo, capturas de la oclusión física vs original y de los huecos en magenta con y sin capas, en `docs/img/` (⌘⇧4 basta).
- R20.4 Verificación final limpia: `xcodebuild clean build`, `swift test`, autopruebas en las tres escenas y demo §1 completa sin errores de validación.

---

## 5. Definición de terminado

- [ ] R16, R17, R18.1–R18.2 y R20 integrados a `main` con `--no-ff` (Must). R18.3 y R19 si hubo tiempo, y si no, listados como pendientes.
- [ ] Todos los commits con el trailer `Co-Authored-By: Claude <noreply@anthropic.com>`.
- [ ] `xcodebuild clean build` y `swift test` en verde en el último commit.
- [ ] Autopruebas en ✓ en `prueba`, `pasillo` y `pisoCubo`; sin errores de Metal durante la demo.
- [ ] Con todos los toggles apagados, la app se comporta igual que v0.3.
- [ ] En la bitácora, el comando exacto del tag para que Santiago lo corra tras su prueba a mano: `git tag -a v0.4.0 -m "…"` (mensaje con hitos y desviaciones).
- [ ] Sin push.

## 6. Pendientes para Santiago (no son trabajo de Claude Code)

- Investigar superficies convexas y por qué la cara hueca "sigue" al observador (ilusión de la máscara hueca, *hollow-face illusion*). Es la tarea que dejó el profesor.
- Siguiente paso del profesor: cargar cualquier escena 3D y poder invertirla desde un punto de vista. La tabla `CatalogoEscenas` y las capas por objeto son el camino natural.
- Idea de aplicación: un videojuego con una cara que "sigue" al jugador sin calcular el seguimiento, porque lo hace la ilusión.
- Revisar si Ito et al. (2013) ya invierten en 1/z antes de presentarlo como aporte propio (pendiente de v0.3).

## 7. Trampas conocidas

| Trampa | Síntoma | Qué hacer |
|---|---|---|
| Capas ocultas con oclusión física | Desde C, el piso oculto tapa al cubo | Capas solo con oclusión original (R19.4) |
| `Uniforms` o vertex layout distintos entre Swift y Metal | Basura, colores raros o profundidad rota | Cambiar los dos lados en el mismo commit; `MemoryLayout.stride` |
| `dMin`/`dMax` calculados solo sobre la combinada | Capas ocultas con profundidad recortada, z-fighting | Calcular sobre todas las capas, con margen 0.001/0.999 |
| Escribir profundidad en el fragment sin attachment de profundidad | No pasa el depth test o falla la validación | Revisar `depthStencilPixelFormat` del visor y del pipeline |
| Pivotes por capa en vez de por combinada | La geometría visible cambia al activar capas | Pivotes siempre de la combinada (§3) |
| Medir huecos con MSAA | Bordes mezclados que no son magenta ni fondo | Medición fuera de pantalla, sin MSAA |
