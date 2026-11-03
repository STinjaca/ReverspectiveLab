# ReverspectiveLab

Genera **reverspectivas** automáticamente a partir de una escena 3D. Una
reverspectiva (Patrick Hughes) es una pieza cuyo relieve está invertido
respecto a la imagen pintada encima: lo que parece cerca está lejos. Al
moverse el observador, la escena parece girar al revés y "seguirlo".

Proyecto final de Computación Visual Interactiva (Uniandes). La pregunta de
investigación compara el ángulo máximo de visión θ_max que predice la
geometría con el ángulo al que la gente reporta que la ilusión se rompe.

![El pasillo texturizado visto desde C](docs/img/pasillo-desde-c.png)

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
- **Prueba** (la de v0.2: esfera, cubo y piso, ahora con baldosa): se elige
  con el argumento de lanzamiento `--escena prueba`.

Para pasar el argumento en Xcode: Product → Scheme → Edit Scheme → Run →
Arguments → "Arguments Passed On Launch" → `+` → `--escena prueba`. En la
terminal:

```sh
open path/to/ReverspectiveLab.app --args --escena prueba
```

Otros argumentos, útiles para capturas repetibles: `--vista pieza`,
`--orbita 10` (grados alrededor de P) y `--espacio 1/z`.

## Requisitos

- macOS 27 con chip Apple, Xcode 27.
- Sin dependencias externas: Swift, SwiftUI, Metal, MetalKit, ModelIO y simd.

## Compilar y probar

```sh
# La app
xcodebuild -project ReverspectiveLab.xcodeproj -scheme ReverspectiveLab \
  -destination 'platform=macOS' build

# Las pruebas del núcleo matemático (sin GPU)
swift test
```

O abrir `ReverspectiveLab.xcodeproj` en Xcode y correr (⌘R). En Debug, la
consola muestra la autoprueba de arranque (7 chequeos); el panel también la
muestra.

```sh
# El documento literate (PDF en docs/literate/, necesita XeLaTeX)
docs/literate/compilar.sh
```

## Controles

- **Orbitar:** dos dedos en el trackpad, o botón central del mouse y
  arrastrar. La órbita gira alrededor del centro de la pieza (P).
- **Desplazar:** Shift + dos dedos, o Shift + botón central y arrastrar.
- **Zoom:** pellizco en el trackpad, o rueda del mouse.
- **Panel derecho:** vista, espacio (Distancia / 1/z), estrategia y `s`,
  paredes, "Ir a C" y datos.

## Estructura

| Carpeta | Contenido |
|---|---|
| `ReverspectiveLab/App/` | SwiftUI: ventana, panel, estado compartido |
| `ReverspectiveLab/Rendering/` | Todo lo que toca Metal: renderer, fotos, pieza, miniaturas, autoprueba |
| `ReverspectiveLab/Core/` | Matemática pura (sin Metal), probada con `swift test` |
| `ReverspectiveLab/Scene/` | Escenas (catálogo, pasillo, prueba), objetos y materiales, texturas, formato de vértices |
| `ReverspectiveLab/Recursos/Texturas/` | Las texturas (lo único que entra al bundle además del código) |
| `ReverspectiveLab/Shaders/` | Todos los shaders |
| `Tests/ReverspectiveCoreTests/` | Pruebas del núcleo |
| `docs/` | Requisitos por release, bitácora (`BITACORA.md`) y capturas (`img/`) |
| `docs/literate/` | El documento *literate programming* de v0.3 (fuente, script y extractor de fragmentos) |

La bitácora tiene una entrada por hito y, al final, el guion de la demo. El
documento literate (`docs/literate/reverspective-v0.3.tex`) explica todo el
código de v0.3 en orden de lectura, citado de los archivos reales.

## Créditos de las texturas

Todas de [Poly Haven](https://polyhaven.com), licencia
[CC0](https://polyhaven.com/license) (dominio público). Se usa solo el mapa
diffuse en 1K, en `ReverspectiveLab/Recursos/Texturas/`.

| Uso | Asset | Autor |
|---|---|---|
| Piso | [Checkered Pavement Tiles](https://polyhaven.com/a/checkered_pavement_tiles) | Amal Kumar |
| Paredes | [Red Brick 03](https://polyhaven.com/a/red_brick_03) | Rob Tuytel |
| Fondo del pasillo | [Wooden Garage Door](https://polyhaven.com/a/wooden_garage_door) | Dimitrios Savva |
| Techo | [Square Tiles 03](https://polyhaven.com/a/square_tiles_03) | Charlotte Baglioni |
