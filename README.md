# ReverspectiveLab

Genera **reverspectivas** automáticamente a partir de una escena 3D. Una
reverspectiva (Patrick Hughes) es una pieza cuyo relieve está invertido
respecto a la imagen pintada encima: lo que parece cerca está lejos. Al
moverse el observador, la escena parece girar al revés y "seguirlo".

Proyecto final de Computación Visual Interactiva (Uniandes). La pregunta de
investigación:

> ¿Hasta qué ángulo una reverspectiva generada automáticamente sigue siendo
> geométricamente consistente con la escena original, y cómo cambia ese
> límite con la estrategia de inversión y la oclusión?

La responde el medidor de ilusión (R21) con los resultados de abajo.

![El pasillo texturizado visto desde C](docs/img/pasillo-desde-c.png)

## Resultados

**θ_max por escena y estrategia.** Es el ángulo del visor al que el error
del medidor pasa 1°. Se mide orbitando alrededor de P, en pasos de 1°, con
s = 1 y la híbrida con s_orden = 0.5. Es el valor que imprime la consola de
Debug; el panel usa pasos de 2°.

| Escena | Global | Por objeto | Híbrida |
|---|---|---|---|
| pasillo | ±7° | ±7° | ±7° |
| prueba | ±9° | ±5° | ±9° |
| cubo | ±9° | ±10° | ±10° |
| calle | ±8° | ±4° | −9° / +8° |
| esfera | ±9° | ±10° | ±12° |
| cara | ±11° | sin ilusión | ±14° |

- **Moviendo la cabeza:** si el visor se traslada paralelo a la pieza en vez
  de orbitar, el pasillo aguanta un grado más (±8°).
- **La cara en Por objeto:** con esta estrategia la cara no produce ilusión,
  porque θ′ sale con el mismo signo que θ y la escena no te sigue.
  θ_max solo cuenta como ilusión cuando θ′/θ < 0.

**Distancia contra 1/z.** Se comparó además la inversión por distancia y
por 1/z: la primera curva los planos y la segunda los conserva (ver las
capturas de v0.3, más abajo). El medidor se aplica sobre 1/z, el espacio
por defecto.

**Huecos (oclusión original).** Es el % de la pieza en pantalla que C nunca
vio.

| Escena | θ = 10° | θ = 20° | θ = 30° | 20° con capas por objeto |
|---|---|---|---|---|
| cubo | 1.6 % | 3.1 % | 4.6 % | 0.0 % |
| esfera | 3.9 % | 7.8 % | 12.0 % | 0.0 % |
| calle | 6.2 % | 10.9 % | 12.8 % | 0.2 % |

**Sobre la percepción.** La literatura mide la ruptura de la ilusión con
personas como una distancia crítica, no como un ángulo. Rogers y Gyani
(2010) reportan unos 85 cm para dos reverspectivas, citado en Galmonte et
al. (2021). Encuentran además que la perspectiva domina sobre la disparidad
binocular. Medir θ_max perceptual con personas queda fuera del alcance de
este proyecto. La app trae la herramienta para ese estudio (⌘E, R27).

## Qué hay de nuevo en v0.6: oclusión y huecos

La inversión reordena la profundidad: desde un lado, el piso invertido tapa
al cubo, como en una pieza construida. En el inspector, sección
**Oclusión**:

- **Física / Original:** con Original, el z-buffer usa la distancia de la
  escena (G0) y no la de la pieza (G1): lo que estaba más cerca de C gana.
- **Ver huecos** y **Medir:** en magenta, lo que el visor ve y C nunca vio;
  el % de la pieza en pantalla que es hueco.
- **Capas por objeto** (solo con Original): cada objeto se compara con su
  propia foto, y lo que otro objeto le tapaba a C (el piso debajo del cubo)
  rellena el hueco con geometría de verdad.

| Física | Original | Huecos | Con capas |
|---|---|---|---|
| ![física](docs/img/r30-oclusion-fisica.png) | ![original](docs/img/r30-oclusion-original.png) | ![huecos](docs/img/r31-huecos-esfera.png) | ![capas](docs/img/r32-capas-esfera.png) |

Además, desde v0.5 la webcam **traslada** el visor (paralelo a la pieza, sin
girar) en vez de orbitarlo, y en la vista Pieza lo mueve al lado contrario
(R29).

## Qué hay de nuevo en v0.4: G0 → G1

La inversión global en 1/z es una **homografía 3D**: una sola matriz 4×4
que deja fijo cada rayo que sale de C. Con `Y = X − C`:

    X' = C + Y / q,    q = ℓ·Y + m,    ℓ = (1 + s)·n,    m = −s

donde `n·Y = 1` es el plano pivote. Con `s` de −1 a 1 hay un camino continuo
de la escena (G0) a la reverspectiva (G1), y desde C ningún paso cambia la
imagen.

- **Pieza (malla):** en vez de pegar la foto sobre una rejilla, se
  transforma la malla original en el vertex shader, con sus texturas y
  mipmaps. La posición va homogénea (`VP·H·X`, sin dividir por q): así la
  GPU interpola la textura bien y maneja lo que pasa por el infinito. Solo
  se pinta lo que ve C (prueba contra la foto de distancia).
- **Modo debug:** aristas de G0 y G1, líneas de visión, puntos de fuga
  físicos (el infinito de G0 queda a distancia finita en G1), plano pivote
  y planos del infinito y de fuga.
- **Medidor de ilusión:** busca el observador rígido que mejor explica lo
  que ve el visor. Da el giro aparente θ′ (negativo: la escena te sigue), el
  error en grados de ángulo visual y el θ_max predicho para un umbral.
- **Cuatro geometrías nuevas:** cubo de esquina, calle con oclusión,
  esfera y cara (la ilusión de la cara hueca), con texturas procedurales.
- **Mipmaps en la foto** de la Pieza (foto), con un interruptor.

| Pasillo como malla, θ = 25°, con el punto de fuga físico | Cubo, calle, esfera y cara (malla, θ = 20°) |
|---|---|
| ![Pasillo como malla orbitado 25°](docs/img/malla-pasillo-orbita-25.png) | ![Las cuatro geometrías nuevas](docs/img/geometrias-v0.4.png) |

Hay un laboratorio web con la misma matemática para experimentar sin
compilar: <https://claude.ai/artifact/ELaTJZqCt9jnD8L9SRK6p4>.

## Qué hace (v0.3)

1. Toma tres fotos de la escena desde una cámara fija C: color, distancia
   radial e ID de objeto (miniaturas abajo a la izquierda). La escena puede
   tener texturas: la foto de color sale texturizada.
2. Convierte las fotos (1024×1024) en una rejilla de triángulos, un
   vértice por píxel.
3. Mueve cada vértice sobre su rayo según una estrategia de inversión
   (**Global**, **Por objeto** o **Híbrida**, con un factor `s`) y en uno de
   dos **espacios**:
   - **Distancia**: voltea la distancia radial (v0.2). Dobla los planos.
   - **1/z**: voltea el inverso de la profundidad. Conserva los planos: un
     pasillo se vuelve una pirámide truncada, como en las piezas de Hughes.
4. Muestra la pieza con la foto de color pegada. Desde C se ve idéntica a
   la escena; al orbitar alrededor de ella, el movimiento se invierte.
5. Marca en rojo las **paredes** (triángulos estirados que rompen la
   ilusión) y muestra θ, el % de paredes y el % de recortados.

| Espacio distancia, θ = 10° | Espacio 1/z, θ = 10° |
|---|---|
| ![Pieza en espacio distancia: paredes curvas](docs/img/pieza-distancia-orbita-10.png) | ![Pieza en espacio 1/z: caras planas](docs/img/pieza-1z-orbita-10.png) |

## Escenas

- **Pasillo** (por defecto): piso de baldosa, paredes de ladrillo, techo de
  baldosa y una puerta al fondo. Un solo objeto con cinco materiales.
- **Cubo de esquina**, **calle**, **esfera** y **cara** (v0.4).
- **Prueba** (la de v0.2: esfera, cubo y piso, ahora con baldosa).

La escena se cambia en vivo con el selector de la barra de herramientas
(vuelve a tomar las fotos desde C). También se puede elegir al arrancar con
`--escena cubo` (o `calle`, `esfera`, `cara`, `prueba`).

Para pasar un argumento en Xcode: Product → Scheme → Edit Scheme → Run →
Arguments → "Arguments Passed On Launch" → `+` → `--escena prueba`. En la
terminal:

```sh
open path/to/ReverspectiveLab.app --args --escena prueba
```

Otros argumentos, útiles para capturas repetibles: `--vista pieza`,
`--orbita 10` (grados alrededor de P), `--s 0.5` (de −1 a 1), `--debug todo`
(todas las capas), `--fotos` (las fotos de C en el visor) y
`--seguir-cabeza` (arranca siguiendo la cabeza con la webcam),
`--cabeza-simulada 10` (el visor donde lo dejaría una cabeza a 10°, sin
cámara), `--cabeza-sin-invertir`, `--oclusion original`, `--huecos` y
`--capas`.

Lo que salió del panel en v0.5 sigue disponible como argumento, para
comparar: `--vista foto` (la pieza de v0.3, con la foto pegada sobre la
rejilla), `--espacio Distancia` (el espacio de v0.2), `--sin-correccion-q`,
`--sin-visibilidad` y `--sin-mipmaps`.

## Requisitos

- macOS 27 con chip Apple, Xcode 27.
- Sin dependencias externas: Swift, SwiftUI, Metal, MetalKit, ModelIO, simd,
  AVFoundation y Vision (la webcam, R28).

## Compilar y probar

```sh
# La app
xcodebuild -project ReverspectiveLab.xcodeproj -scheme ReverspectiveLab \
  -destination 'platform=macOS' build

# Las pruebas del núcleo matemático (sin GPU)
swift test
```

O abrir `ReverspectiveLab.xcodeproj` en Xcode y correr (⌘R). En Debug, la
consola muestra la autoprueba de arranque (12 chequeos); el inspector también
la muestra, en "Diagnóstico".

```sh
# El documento literate (PDF en docs/literate/, necesita XeLaTeX)
docs/literate/compilar.sh
```

## Controles

- **Orbitar:** dos dedos en el trackpad, o botón central del mouse y
  arrastrar. La órbita gira alrededor del centro de la pieza (P).
- **Desplazar:** Shift + dos dedos, o Shift + botón central y arrastrar.
- **Zoom:** pellizco en el trackpad, o rueda del mouse.
- **Barra de herramientas:** la escena; la vista (⌘1 Escena, ⌘2 Pieza);
  Ir a C (⌘0); reiniciar la órbita; Fotos de C (⇧⌘F); Seguir cabeza (⇧⌘C)
  y Centrar (⌥⌘C); inspector (⌥⌘I).
- **Seguir cabeza (webcam):** el visor se traslada con tu cabeza,
  paralelo a la pieza y sin girar: la pantalla es una ventana. En Escena va
  al mismo lado que tú; en Pieza, al contrario (así el muro de tu lado se
  sigue viendo de canto). La primera vez macOS pide permiso para la cámara.
  Al encontrar la cara se centra solo; **Centrar** vuelve a tomar tu
  posición como θ = 0. Un gesto del trackpad manda hasta el próximo cuadro
  de la cámara (el zoom sigue funcionando). Sin permiso o sin cámara, el
  indicador lo dice y la app sigue con el trackpad.
- **Sobre el visor:** θ (dónde está el visor), θ′ (dónde "cree" estar) y si
  la ilusión se sostiene.
- **Inspector:** Inversión (`s`), Oclusión (física u original, huecos,
  capas por objeto), Medidor de ilusión (error, θ_max, umbral y curva) y
  Capas (G0, G1 y sus fugas, planos, rayos de C).
- **Experimento** (⌘E) y **Registrar ruptura** (⌘R): herramienta lista para
  un estudio con personas. Anotan en `respuestas.txt` dónde dice alguien
  que se rompió la ilusión, al lado del θ_max que predice el medidor.
  Protocolo en la bitácora (R27).
- **Ayuda → Autoprueba…** (⇧⌘A): los chequeos de arranque y los pivotes de
  la escena, en una ventana aparte.

## Estructura

| Carpeta | Contenido |
|---|---|
| `ReverspectiveLab/App/` | SwiftUI: ventana, panel, estado compartido |
| `ReverspectiveLab/Rendering/` | Todo lo que toca Metal: renderer, fotos, pieza (foto y malla), líneas de debug, miniaturas, autoprueba |
| `ReverspectiveLab/Core/` | Matemática pura (sin Metal), probada con `swift test`: inversión, homografía, guías de debug, medidor de ilusión |
| `ReverspectiveLab/Scene/` | Escenas (catálogo y seis escenas), objetos y materiales, texturas (Poly Haven y procedurales), formato de vértices |
| `ReverspectiveLab/Recursos/Texturas/` | Las texturas (lo único que entra al bundle además del código) |
| `ReverspectiveLab/Shaders/` | Todos los shaders |
| `Tests/ReverspectiveCoreTests/` | Pruebas del núcleo |
| `docs/` | Requisitos por release, bitácora (`BITACORA.md`) y capturas (`img/`) |
| `docs/literate/` | El documento *literate programming* de v0.3 (fuente, script y extractor de fragmentos) |

Los requisitos de cada release están en `docs/` (v0.4:
`docs/reverspective-lab-requisitos-v0.4.md`). La bitácora tiene una entrada por hito y, al final, el guion de la demo. El
documento literate (`docs/literate/reverspective-v0.3.tex`) explica todo el
código de v0.3 en orden de lectura, citado de los archivos reales.

## Referencias

- Galmonte, A., et al. (2021). Further Empirical Evidence on Patrick
  Hughes' Reverspectives: A Pilot Study. *Vision*, 5(1), 2.
  <https://doi.org/10.3390/vision5010002>
- Rogers, B., y Gyani, A. (2010). Binocular disparities, motion parallax
  and geometric perspective in Patrick Hughes's 'Reverspectives'.
  *Perception*, 39(3), 330–348.
- Casiez, G., Roussel, N., y Vogel, D. (2012). 1€ Filter: A Simple
  Speed-based Low-pass Filter for Noisy Input in Interactive Systems. CHI
  2012 (el suavizado de la cabeza, `Core/FiltroUnEuro.swift`).

## Créditos de las texturas

Las escenas de v0.4 usan texturas procedurales, pintadas en código
(`ReverspectiveLab/Scene/TexturasProcedurales.swift`). Las del pasillo y la
escena de prueba:

Todas de [Poly Haven](https://polyhaven.com), licencia
[CC0](https://polyhaven.com/license) (dominio público). Se usa solo el mapa
diffuse en 1K, en `ReverspectiveLab/Recursos/Texturas/`.

| Uso | Asset | Autor |
|---|---|---|
| Piso | [Checkered Pavement Tiles](https://polyhaven.com/a/checkered_pavement_tiles) | Amal Kumar |
| Paredes | [Red Brick 03](https://polyhaven.com/a/red_brick_03) | Rob Tuytel |
| Fondo del pasillo | [Wooden Garage Door](https://polyhaven.com/a/wooden_garage_door) | Dimitrios Savva |
| Techo | [Square Tiles 03](https://polyhaven.com/a/square_tiles_03) | Charlotte Baglioni |
