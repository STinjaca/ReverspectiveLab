# Bitácora — ReverspectiveLab

Una entrada por hito. Qué se hizo, qué conceptos nuevos aparecen y dónde
mirarlos. Las desviaciones respecto a los requisitos (`REQUISITOS-v0.2.md`,
`reverspective-lab-requisitos-v0.3.md`) van al final.

Desde v0.3 la explicación larga está en el documento *literate
programming* (`docs/literate/`, ver R15): aquí cada entrada de v0.3 es
corta y dice en qué capítulo del PDF está explicada.

---

## R1 — Fotos una sola vez + autoprueba

**Qué se hizo**

- Las fotos de C ya no se toman en cada frame: se toman una vez al crear el
  `Renderer`, antes del primer frame.
- Después de tomarlas, la CPU las copia a arreglos de Swift (`FotosLeidas`):
  color, distancia e ID, fila por fila con la fila 0 arriba.
- En DEBUG hay un interruptor, `Renderer.fotosEnCadaFrame`, para volver a
  tomarlas en cada frame. Sirve para verlas en la captura de GPU de Xcode.
- Al arrancar en DEBUG corre una autoprueba con valores conocidos de la
  escena. La consola muestra:

  ```
  Autoprueba de arranque:
    ✓ Distancia en (128, 128) ≈ 4.0 — medido 4.0006466
    ✓ ID en (128, 128) = 1 (esfera) — medido 1
    ✓ ID en (0, 0) = 0 (fondo) — medido 0
    ✓ Fila 255 tiene piso (ID 3) — 256 de 256 píxeles
  ```

**Conceptos nuevos**

- **`commit()` y `waitUntilCompleted()`.** `commit()` manda el command buffer
  a la GPU y vuelve enseguida: la GPU trabaja en paralelo. `waitUntilCompleted()`
  bloquea el hilo hasta que la GPU termina. Hay que esperar antes de leer
  una textura desde la CPU; si no, se leen ceros o datos viejos.
- **`getBytes(_:bytesPerRow:from:mipmapLevel:)`.** Copia los píxeles de una
  textura a memoria de la CPU. `bytesPerRow` es cuánto ocupa una fila en el
  destino: aquí `ancho × bytes por píxel`, sin relleno. Funciona sin pasos
  extra porque las texturas están en `.shared` (en un chip Apple, CPU y GPU
  comparten la memoria).
- **`[T](unsafeUninitializedCapacity:)`.** Crea un arreglo de Swift y deja
  escribir directamente en su memoria. Así `getBytes` copia una sola vez,
  sin un búfer intermedio.
- **`#if DEBUG`.** Código que solo se compila en el esquema Debug. La
  autoprueba y `fotosEnCadaFrame` no existen en Release.
- **`static` dentro de `init`.** Antes de `super.init()` todavía no se puede
  usar `self`, así que `tomarFotos` es `static` y recibe lo que necesita
  como parámetros. Así `fotosLeidas` puede ser `let`.

**Dónde mirar**

- `Rendering/Renderer.swift` → `tomarFotos`, `fotosEnCadaFrame`, `autoprueba`.
- `Rendering/FotosC.swift` → `leer()`, `copiar`, `FotosLeidas`.
- `Rendering/Autoprueba.swift` → los chequeos y por qué se espera cada valor.

**Deuda que sigue**

- El loop de dibujo está duplicado en `Renderer.draw` y `PasadaFotos.tomar`
  (permitido por §6 de los requisitos).

---

## R2 — Ver las fotos en pantalla

**Qué se hizo**

- Abajo a la izquierda del visor hay tres miniaturas de 160×160 puntos:
  **Color** (la foto tal cual), **Distancia** (grises: cerca claro, lejos
  oscuro, fondo negro) e **ID** (colores falsos: esfera roja, cubo verde,
  piso azul, fondo negro).
- Se verificó la orientación con una captura: el piso queda abajo y el cubo
  a la derecha de la esfera, igual que en la escena.

**Conceptos nuevos**

- **Dibujar sin vertex buffer (`[[vertex_id]]`).** `drawPrimitives(.triangle,
  vertexStart: 0, vertexCount: 6)` llama al vertex shader 6 veces y le pasa
  el número de vértice. El shader saca las esquinas de un arreglo fijo. Para
  un cuadrado que llena la pantalla no hace falta subir datos.
- **`setViewport`.** Dice en qué rectángulo del drawable cae el espacio NDC
  (−1…1). Se cambia el viewport antes de cada miniatura y el mismo cuadrado
  sale en tres lugares. Se da en **píxeles** y con y desde **arriba**; por
  eso se multiplica por la escala de la pantalla (2 en Retina).
- **Texturas de enteros (`texture2d<ushort>` + `read`).** La foto de ID es
  `r16Uint`. No se puede `sample()`, porque el sampler mezcla vecinos y
  mezclar IDs no tiene sentido. `read(uint2)` lee un píxel exacto en
  coordenadas de píxel.
- **Depth state `.always` sin escritura.** Las miniaturas se dibujan en el
  mismo encoder que la escena, que tiene buffer de profundidad. Con
  `.always` y sin escribir, quedan siempre encima sin estorbar la escena.
- **`pushDebugGroup`/`popDebugGroup`.** Ponen nombre a un grupo de órdenes
  en la captura de GPU de Xcode, para encontrarlas fácil.
- **`overlay` de SwiftUI.** Las etiquetas son `Text` de SwiftUI encima de la
  vista Metal (escribir texto en Metal es mucho trabajo). Usan las mismas
  medidas en puntos que las miniaturas (`Miniaturas.lado`, …), y
  `allowsHitTesting(false)` deja pasar los gestos a la vista Metal.

**Dónde mirar**

- `Shaders/Shaders.metal` → `vs_miniatura`, `fs_miniatura`, `colorDeID`.
- `Rendering/Miniaturas.swift` → pipeline, viewport por miniatura.
- `Rendering/FotosC.swift` → `rangoDistancias()` (d_min y d_max en la CPU).
- `App/ContentView.swift` → las etiquetas.

**Decisiones**

- Un solo fragment shader con un `tipo` (0, 1, 2) en vez de tres pipelines:
  las tres fotos comparten el cuadrado y el viewport, y así hay un solo
  lugar que leer.
- El gris de la distancia va de 1.0 (lo más cerca) a 0.15 (lo más lejos),
  no a 0. Así el punto más lejano no se confunde con el fondo negro.

---

## R3 — Núcleo puro y probado

**Qué se hizo**

- Carpeta `ReverspectiveLab/Core/` con toda la matemática del pipeline, sin
  Metal: `Camara` y `MatrixMath` (movidos aquí), rayos, mediana, inversión,
  rejilla y posiciones de la pieza.
- `Package.swift` en la raíz: con `swift test` se corren 20 pruebas desde la
  terminal, sin abrir Xcode ni la app. El paquete apunta a la misma carpeta
  `Core/` que compila la app (carpeta sincronizada), así que no hay copias.
  No chocó con el `.xcodeproj`.
- **R7.1 adelantado:** la inversión ya usa la fórmula general de las tres
  estrategias. "Global" y "Por objeto" son casos con nombre, y hay una prueba
  que confirma que reproducen las fórmulas de R3.5.

**Conceptos nuevos**

- **Swift Package Manager.** `Package.swift` describe *targets*: una
  librería (`ReverspectiveCore`) y un target de pruebas. `swift test`
  compila los dos y corre las pruebas. `.build/` es su carpeta de trabajo y
  está en `.gitignore`.
- **Swift Testing (`import Testing`).** Una prueba es una función con
  `@Test`; `#expect(condición)` la revisa y, si falla, muestra los valores.
  `@Test(arguments: [...])` corre la misma prueba con varios casos (las 4
  esquinas, varias estrategias…).
- **`@testable import`.** Deja que las pruebas usen lo que no es `public`.
  Así el núcleo no necesita marcar todo como público.
- **`extension Camara`.** Agrega métodos a un tipo desde otro archivo. Los
  rayos viven en `Rayos.swift`, pero se usan como `camaraC.rayo(i:j:n:)`.
- **Tiras de triángulos con reinicio.** En `.triangleStrip`, cada índice
  nuevo forma un triángulo con los dos anteriores. Una fila de N columnas
  sale con 2N índices en vez de 6(N−1). `0xFFFFFFFF` corta la tira, y Metal
  invierte solo los triángulos impares para que todos queden con la misma
  orientación.

**Dónde mirar**

- `Core/Rayos.swift` → del píxel (i, j) al rayo en el mundo, paso a paso.
- `Core/Mediana.swift` → por qué mediana y no promedio.
- `Core/Inversion.swift` → `Estrategia`, `Pivotes`, la fórmula general y el recorte.
- `Core/Rejilla.swift` → el orden de los índices y la orientación.
- `Core/GeometriaPieza.swift` → `p' = C + r·d'`.
- `Tests/ReverspectiveCoreTests/` → una prueba por propiedad; la de ida y
  vuelta (`RayosTests`) es la que protege contra imágenes de cabeza.

**Decisiones**

- `Estrategia` ya tiene el caso `.hibrida`, pero la interfaz lo va a mostrar
  hasta R7.
- Los vértices de fondo quedan sobre su rayo a la distancia del pivote
  global (no en el origen ni en C): no se ven, pero no producen números
  raros si algún día se dibujan por error.

---

## R4 — La pieza invertida en el visor

**Qué se hizo**

- `Pieza` (en `Rendering/`) lleva la malla rejilla a la GPU: un vértice por
  píxel, en las posiciones que calcula el núcleo, con la foto de color como
  textura y sin iluminación.
- El `Renderer` tiene un `modo` (`.escena` / `.pieza`). La interfaz para
  cambiarlo llega en R5.
- El loop que dibuja la escena pasó a su propio método, `dibujarEscena`.
- Nueva autoprueba: se dibuja la pieza desde C y se compara con la foto de
  color. Resultado: **0.00/255** de diferencia media en 36 129 píxeles.

**Conceptos nuevos**

- **`MTLVertexDescriptor` con dos buffers.** Un vértice puede armarse con
  datos de varios buffers. Aquí la posición viene del buffer 0 (cambia con
  cada inversión) y la UV y la marca de válido del buffer 1 (fijos). El
  descriptor dice qué atributo sale de qué buffer, con qué offset y stride.
- **`SIMD3<Float>` mide 16 bytes, no 12.** Swift la alinea como un float4.
  Por eso el stride del buffer de posiciones se mide con
  `MemoryLayout<SIMD3<Float>>.stride`, y no se escribe a mano.
- **`drawIndexedPrimitives` con `.triangleStrip` y `.uint32`.** Toda la malla
  sale en una sola llamada; el `0xFFFFFFFF` de la rejilla separa las filas.
- **`discard_fragment()`.** El fragment shader puede decidir no pintar un
  píxel. La marca "válido" (1 en objetos, 0 en fondo) se interpola en el
  triángulo; si queda por debajo de 1, el triángulo toca el fondo y se
  descarta. Así se borra el fondo sin cambiar los índices.
- **Buffer nuevo en vez de sobrescribir.** La GPU puede estar dibujando un
  frame anterior con el buffer de posiciones. Si se escribe encima mientras
  lo lee, sale un frame mezclado. Crear uno nuevo es lo más simple: el
  command buffer en vuelo retiene el viejo y después se libera solo.
- **Dibujar en una textura y leerla (autoprueba).** Igual que las fotos: un
  render pass a mano sobre una textura `.shared`, `waitUntilCompleted` y
  `getBytes`.
- **Regla top-left de rasterización.** Un píxel cuyo centro cae justo sobre
  el borde de un triángulo se pinta solo si es el borde de arriba o el de la
  izquierda. Así dos triángulos vecinos no pintan dos veces el mismo píxel.
  Es lo que deja sin pintar la última fila y la última columna de la pieza
  (ver Desviaciones).

**Dónde mirar**

- `Rendering/Pieza.swift` → buffers, `descriptorVertices`, `actualizar`, `dibujar`.
- `Shaders/Shaders.metal` → `vs_pieza`, `fs_pieza`.
- `Rendering/Renderer.swift` → `ModoVista`, el `switch modo` en `draw`.
- `Rendering/Autoprueba.swift` → `revisarPiezaDesdeC`.

**Deuda que sigue**

- El loop de la escena sigue duplicado entre `Renderer.dibujarEscena` y
  `PasadaFotos.tomar`. La pieza no lo usa (dibuja con una sola llamada), así
  que no apareció una tercera copia.

---

## R5 — Interfaz de la demo

**Qué se hizo**

- Panel a la derecha (280 puntos) con cuatro secciones: **Vista** (escena
  original / pieza invertida), **Inversión** (estrategia y `s`), **Cámara**
  ("Ir a C", "Reiniciar órbita" y θ con un decimal) y **Datos** (pivotes en
  uso, % recortados y la autoprueba, con el valor medido al pasar el cursor).
- `EstadoVisor` es el estado que comparten SwiftUI y el `Renderer`. Ahí
  viven el modo, los parámetros de la inversión y la cámara del visor.
- La órbita gira alrededor de **P** (el centro de la pieza visto desde C),
  no del origen. El visor arranca en C mirando a P.
- P y θ están en el núcleo (`Core/Angulo.swift`), con pruebas.
- Verificado con capturas a ±10°: en la escena, al orbitar −10° el cubo se
  pega a la esfera y a +10° se separa; en la pieza pasa **al revés**. Esa
  es la ilusión.

**Conceptos nuevos**

- **`@Observable`.** Marca una clase para que SwiftUI vigile sus
  propiedades: cada vista que lee una propiedad se redibuja cuando esa
  propiedad cambia. No hace falta avisar a mano.
- **`@State` y `@Bindable`.** `@State` en `ContentView` hace que el
  `EstadoVisor` viva lo mismo que la ventana. `@Bindable` en el panel deja
  sacar *bindings* (`$estado.parametros.s`) para conectar pickers y sliders
  directamente a las propiedades.
- **Estado compartido con Metal.** El `Renderer` no es una vista de SwiftUI:
  simplemente guarda una referencia al mismo `EstadoVisor` y lo lee en cada
  `draw`. Las dos partes corren en el hilo principal, así que no hay
  carreras.
- **Detectar "sucio" comparando.** `ParametrosInversion` es `Equatable`. En
  cada frame, el `Renderer` compara los parámetros del estado con los que
  usó la última vez; si cambiaron, recalcula la pieza una vez. Así la
  interfaz no tiene que avisar a nadie.
- **Propiedad calculada (`var theta: Float? { … }`).** θ no se guarda: se
  calcula cada vez que se lee, a partir de la cámara actual. Nunca queda
  desactualizado.
- **`atan2(|a×b|, a·b)` para ángulos.** Da el ángulo entre dos vectores sin
  los problemas de `acos` cerca de 0° (pérdida de precisión, o NaN si el
  redondeo deja el coseno en 1.0000001).

**Dónde mirar**

- `App/EstadoVisor.swift` → `preparar`, `irAC`, `reiniciarOrbita`, `theta`.
- `App/PanelControl.swift` → el panel.
- `Rendering/Renderer.swift` → `actualizarPiezaSiCambio`, `aplicar(_:)`.
- `Core/Angulo.swift` → `puntoP`, `anguloTheta`.

**Decisiones**

- "Ir a C" pone el visor exactamente en C (posición y distancia). "Reiniciar
  órbita" vuelve a θ = 0 pero conserva el zoom. En esta escena el visor
  arranca en C, así que al principio los dos hacen lo mismo.
- La pieza se recalcula también en modo escena, para que el % de
  recortados del panel esté al día aunque no se esté viendo la pieza.
- El selector de estrategia muestra solo Global y Por objeto; "Híbrida"
  llega con su slider en R7.
- `ModoVista` pasó de `Renderer.swift` a `EstadoVisor.swift`, porque ahora
  es parte del estado compartido.

---

## R6 — Paredes

**Qué se hizo**

- El núcleo detecta las **paredes** (`Core/Paredes.swift`): un triángulo
  con sus tres vértices válidos es pared si d' salta más que τ entre dos
  vértices (diferencia relativa al más cercano) o si cambia el ID. Se
  calcula en la CPU junto con las posiciones, cada vez que cambian la
  estrategia, `s` o τ.
- Panel, sección **Paredes**: "Resaltar paredes" (60 % rojo), slider τ
  (por defecto 0.08) y "Caras traseras en azul". En **Datos**, el % de
  triángulos válidos que son pared.
- Nueva autoprueba: desde C no se ve ninguna cara trasera. Es sensible: si
  se voltea la orientación, falla con 36 222 píxeles azules.

Medido en la escena de prueba (τ = 0.08):

| Estrategia | s | % paredes | bordes entre objetos con salto > τ | salto medio en esos bordes | saltos dentro de un objeto |
|---|---|---|---|---|---|
| Global | 1 | 3.2 % | 281 de 473 | 0.91 | 1 816 |
| Global | 0.5 | 0.8 % | 219 de 473 | 0.47 | 82 |
| Por objeto | 1 | 3.5 % | 473 de 473 | 2.90 | 2 042 |
| Por objeto | 0.5 | 1.6 % | 473 de 473 | 2.08 | 654 |

**Conceptos nuevos**

- **Aprovechar el relleno de `SIMD3`.** La marca de pared viaja en la `w`
  del buffer de posiciones (`SIMD4<Float>`: xyz = posición, w = pared). Una
  `SIMD3` ya ocupaba 16 bytes, así que no cuesta memoria extra. En el
  `MTLVertexDescriptor`, el atributo 3 lee un `float` en el offset 12 del
  mismo buffer.
- **`[[front_facing]]`.** Un parámetro del fragment shader que dice si el
  triángulo se ve por delante. Lo decide el orden en que aparecen sus
  vértices en pantalla, comparado con `setFrontFacing`. Metal toma por
  defecto el sentido horario; la rejilla es antihoraria vista desde C, así
  que se pide `.counterClockwise`.
- **Marca por vértice interpolada.** La GPU no sabe de triángulos "pared":
  cada vértice dice si toca una pared (0/1) y el rasterizador interpola.
  Por eso el rojo se derrama un poco en los triángulos vecinos que
  comparten esos vértices. Es aproximado a propósito; para la demo basta.
- **`mix(a, b, t)`.** Mezcla lineal en Metal: `a·(1 − t) + b·t`. Con t = 0.6
  queda 60 % del color de tinte.

**Dónde mirar**

- `Core/Paredes.swift` → la definición y por qué la diferencia es relativa.
- `Shaders/Shaders.metal` → `fs_pieza` (tintes) y `PiezaUniforms`.
- `Rendering/Pieza.swift` → `descriptorVertices` (atributo 3), `crearBufferPosiciones`.
- `Rendering/Autoprueba.swift` → `revisarCarasDesdeC`, `dibujarDesdeC`.

**Cómo se verificó**

- Las capturas automáticas de esta parte no sirvieron: la ventana de la app
  recibía gestos del trackpad mientras estaba al frente, y θ no quedaba
  donde se pedía. Por eso la orientación se verifica con la autoprueba y
  los porcentajes se midieron en la CPU (no dependen de la cámara). Falta
  confirmar a mano, orbitando, que el rojo aparece en los contornos y
  crece con θ.

---

## R7 — Estrategia híbrida

**Qué se hizo**

- R7.1 ya estaba hecho desde R3: el núcleo usa una sola fórmula,
  `d' = [D + (D − d_b)·s_orden] + (d_b − d)·s_relieve`, y "Global" y "Por
  objeto" son casos con nombre (`ParametrosInversion.sOrden`). Una prueba
  confirma que reproduce exactamente las dos fórmulas de R3.5. El recorte
  aplica igual a las tres.
- R7.2: el selector de estrategia muestra **Híbrida**. En ese modo aparece
  un segundo slider, `s_orden` (−1 a 1, por defecto 0.5). El slider `s` de
  siempre es `s_relieve`. En Datos se ven D y los pivotes por objeto.

**Conceptos nuevos**

- **`ForEach(Estrategia.allCases, …)`.** `CaseIterable` le da al enum la
  lista de todos sus casos. El selector se arma solo, y si algún día se
  agrega una estrategia aparece sin tocar el panel.
- **Vistas condicionales (`if` dentro de `body`).** SwiftUI permite `if` en
  la descripción de la vista: el slider de `s_orden` existe solo cuando la
  estrategia es híbrida.

**Dónde mirar**

- `Core/Inversion.swift` → `distanciaInvertida`, `ParametrosInversion.sOrden`.
- `App/PanelControl.swift` → sección Inversión y `pivotes`.

**Para probar a mano**

- Con Híbrida, `s_orden = s` debe verse igual que Global, y `s_orden = −1`
  igual que Por objeto (el % de paredes del panel debe coincidir).

---

## R9 — Ajustes antes del tag

Vino de la prueba a mano: desde C la pieza se veía **borrosa** y la silueta
de la esfera tenía **serrucho**. La autoprueba daba 0.00/255 porque compara
a la resolución de la foto, pero en pantalla esa foto se ampliaba 4–6 veces.

**Qué se hizo**

- **N = 1024** (antes 256) para fotos y rejilla: un millón de vértices. Las
  autopruebas ya usaban N/2 y N−1; ahora dicen (512, 512) y fila 1023, y
  siguen en ✓ (pieza desde C: 0.00/255 en 583 513 píxeles). Las pruebas de
  la rejilla corren con N = 3, 256, 768 y 1024.
- **Recalcular más rápido** con un millón de vértices: el buffer de
  posiciones se escribe directo (sin arreglo intermedio), los pivotes por
  objeto se buscan en un arreglo y no en un diccionario, y los arreglos de
  la geometría se crean del tamaño final.
- **MSAA 4×** en el visor: `sampleCount = 4` en la vista y
  `rasterSampleCount = 4` en los tres pipelines que dibujan en ella
  (escena, pieza, miniaturas). Las pasadas fuera de pantalla (fotos,
  autopruebas) siguen con una muestra; la foto de ID nunca se promedia.
- **Pared = solo salto de d'** (> τ). Ya no cuenta "IDs distintos".
- **Los docs no entran en la app.** El `project.pbxproj` commiteado solo
  sincroniza la carpeta `ReverspectiveLab/`; `docs/` y el README quedan
  fuera del bundle (verificado en la build limpia). El cambio local que
  agrega `docs/` al target **no se commiteó**: hay que descartarlo (ver
  abajo).

**Mediciones** (Mac con chip Apple, ventana de 800×786 px en una pantalla
de 180 Hz, `preferredFramesPerSecond = 60`, MSAA 4×, N = 1024):

| Medida | Debug (`-Onone`) | Release |
|---|---|---|
| `tomarFotos` (GPU + copia a la CPU) | 6–16 ms | 11 ms |
| Recalcular la pieza (cambio de `s`) | ~370 ms (antes de optimizar: ~490) | 11 ms mediana, 23 ms máx. |
| FPS orbitando | 59.0–59.3 | 58.4–59.2 |
| Frames con intervalo > 25 ms (de 600) | 1 | 1 |
| GPU por frame orbitando | 5.9 ms mediana, 7.7 ms p95 | 5.6 ms mediana, 7.5 ms p95 |

- Los ~59 FPS son el ritmo de 60 FPS sobre una pantalla de 180 Hz (un
  frame cada 3 refrescos), no caídas: en 600 frames solo uno tardó más de
  25 ms (28 ms). La GPU usa unos 6 de los 16.7 ms disponibles. Antes de
  MSAA eran 3.5 ms.
- En Debug, el desglose del recálculo es geometría ~160 ms, paredes
  ~145 ms y buffer ~70 ms. Con N = 768, Debug tardaba 220 ms: bajar la
  resolución **no** cumplía tampoco el límite en Debug (ver Desviaciones).

**Paredes con la nueva definición** (N = 1024, τ = 0.08; pivotes D = 4.211,
esfera 4.250, cubo 5.831, piso 3.743; 1 167 132 triángulos válidos, de ellos
1 900 en bordes entre objetos):

| Estrategia | s | s_orden | % paredes | paredes | en bordes entre objetos | dentro de un objeto | % recortados |
|---|---|---|---|---|---|---|---|
| Global | 1 | (= s) | 0.61 % | 7 069 | 1 078 de 1 900 | 5 991 | 1.23 % |
| Global | 0.5 | (= s) | 0.07 % | 850 | 850 de 1 900 | 0 | 0.00 % |
| Por objeto | 1 | (−1) | 0.65 % | 7 603 | 1 900 de 1 900 | 5 703 | 2.56 % |
| Por objeto | 0.5 | (−1) | 0.16 % | 1 900 | 1 900 de 1 900 | 0 | 0.00 % |
| Híbrida | 1 | 0.5 | 0.67 % | 7 841 | 1 900 de 1 900 | 5 941 | 1.52 % |
| Híbrida | 0.5 | 0 | 0.15 % | 1 798 | 1 798 de 1 900 | 0 | 0.00 % |

**Resultado registrado:** "Por objeto" **no** da menos paredes que "Global";
da más (0.65 % contra 0.61 % con s = 1; 0.16 % contra 0.07 % con s = 0.5).
La diferencia está en los bordes de oclusión: con "Por objeto" todos los
bordes entre objetos son pared (1 900 de 1 900), con "Global" solo 1 078 (o
850 con s = 0.5). La global solo invierte el signo de cada diferencia
(`Δd' = −s·Δd`); "Por objeto" lleva cada objeto a su propio pivote, y en la
silueta de la esfera el piso de atrás termina mucho más cerca que el borde
de la esfera. Es un hallazgo, no un error.

Ojo: el % de paredes depende de N. Con más resolución hay muchos más
triángulos, pero las paredes crecen solo con el largo de los bordes. Solo
se comparan porcentajes medidos con el mismo N (la tabla de R6 era con 256).

**Conceptos nuevos**

- **MSAA (multisample antialiasing).** Cada píxel guarda 4 muestras de
  cobertura y profundidad; el fragment shader corre una vez por píxel, pero
  el borde de un triángulo cubre solo algunas muestras. Al final se
  promedian (*resolve*) y el borde sale suave. Todo pipeline que dibuja en
  un destino con 4 muestras tiene que declarar `rasterSampleCount = 4`; si
  no coinciden, Metal da error de validación.
- **`MTLBuffer.contents()` + `bindMemory`.** Con un buffer `.shared` la CPU
  puede escribir directo en la memoria que lee la GPU. Evita armar un
  arreglo de Swift de un millón de elementos solo para copiarlo.
- **Debug vs Release.** Debug compila sin optimizar (`-Onone`) para poder
  depurar paso a paso. Las operaciones con `SIMD3` y los arreglos son
  mucho más lentos así: el mismo recálculo tarda ~370 ms en Debug y ~11 ms
  en Release. Para medir rendimiento hay que mirar Release.
- **Recursos de una carpeta sincronizada.** Xcode copia al bundle todo lo
  que no es código dentro de una carpeta sincronizada del target (un `.md`,
  un `.png`, hasta un `.orig` olvidado). Por eso `docs/` no debe estar
  sincronizada en el target de la app.

**Dónde mirar**

- `Rendering/FotosC.swift` → `tamaño` por defecto y por qué 1024.
- `Rendering/Renderer.swift` → `vista.sampleCount`, `rasterSampleCount`.
- `Rendering/Pieza.swift` → `crearPipeline(…muestras:)`, `crearBufferPosiciones`.
- `Core/Inversion.swift` → `Pivotes.pivote(de:)`.
- `Core/Paredes.swift` → la definición nueva.

**Para Santiago**

- **Descartar el cambio local de `project.pbxproj`** (agrega `docs/` al
  target y mete los `.md` y la captura en la app):
  `git restore ReverspectiveLab.xcodeproj/project.pbxproj`
- **Crear el tag** después de la prueba a mano, sobre `main`:

  ```sh
  git switch main
  git tag -a v0.2.0 -m "ReverspectiveLab v0.2.0

  Hitos: R1 fotos una vez + autoprueba, R2 miniaturas, R3 núcleo probado,
  R4 pieza invertida, R5 interfaz, R6 paredes, R7 estrategia híbrida,
  R9 ajustes (N = 1024, MSAA 4×, pared = solo salto de d', docs fuera
  del bundle). R8 descartado.

  Desviaciones: R4.5 compara solo el interior de la imagen; Por objeto
  no da menos paredes que Global (resultado registrado); en Debug
  recalcular la pieza tarda ~370 ms (límite de 150 ms medido en Release)."
  ```

---

## R10 — Ordenar lo pendiente (v0.3)

**Qué se hizo**

- El trabajo sin commit de `main` pasó a `feat/r10-orden` en tres commits:
  el desplazamiento de la cámara (`Camara.desplazar`, con prueba), la
  tabla de atajos (`MapaAtajos`) con Shift + arrastre o Shift + dos dedos
  para desplazar, y las notas de investigación de `docs/`.
- `Untitled.swift` se borró.
- El piso de `EscenaPrueba` estaba comentado solo en el directorio de
  trabajo: no había commit ni mensaje que explicara por qué. Se reactivó, y
  el chequeo "fila N−1 con ID del piso" volvió a ✓ (estaba en ✗, 0 de 1024).
- `xelatex` está instalado (`/Library/TeX/texbin/xelatex`): R15 puede
  compilar el PDF.
- Antes de mover nada quedó un respaldo: `git stash list` muestra
  "respaldo antes de R10". Se puede borrar con `git stash drop` cuando ya
  no haga falta.

**Dónde está explicado:** capítulo "Decisiones y desviaciones" del PDF.

---

## R11 — Texturas en la escena (v0.3)

**Qué se hizo**

- UV en el formato de vértices (atributo 2), con offsets y stride medidos
  con `MemoryLayout` (0, 12, 24; stride 32), iguales a lo que da ModelIO.
- `Uniforms` ganó `uvEscala` y `usaTextura` en Swift y en Metal (stride 176,
  fijado con `static_assert` en el shader y `assert` en Debug).
- `sombrear` lee la textura con un sampler `repeat` + lineal + mipmaps
  lineales + anisotropía 8. La usan `fs_main` y `fs_fotos`: la foto de color
  sale texturizada.
- `Texturas` carga los JPG con `MTKTextureLoader` (`.generateMipmaps: true`,
  `.SRGB: false`). Cuatro texturas CC0 de Poly Haven en
  `Recursos/Texturas/`; solo ellas y el metallib entran al bundle.
- El loop de dibujo duplicado pasó a `Escena.dibujarObjetos` (deuda de v0.2).
- El piso de la escena de prueba tiene baldosa. Autoprueba 6/6, pieza desde
  C 0.00/255, sin errores de validación de Metal.

**Decisión:** `.SRGB: false` porque todo el pipeline trabaja en gamma
(drawable `bgra8Unorm` y foto `rgba8Unorm`, ninguno sRGB). Cargar como sRGB
oscurecería las texturas al lado de los colores planos.

**Dónde está explicado:** PDF, capítulo "R11 — Texturas en la escena".

---

## R12 — Objeto y material (v0.3)

**Qué se hizo**

- `ObjetoEscena` = nombre + ID + una o más `Superficie` (malla, matriz y
  `Material`). `Material` = color, textura y `uvEscala`.
- `Escena.dibujarObjetos` recorre objetos y superficies; el ID que va a la
  foto es siempre el del objeto.
- La escena de prueba quedó con una superficie por objeto. Autoprueba y
  `swift test` idénticos a R11.

**Dónde está explicado:** PDF, capítulo "R12 — Objeto y material".

---

## R13 — El pasillo y el catálogo de escenas (v0.3)

**Qué se hizo**

- `CatalogoEscenas` (`prueba`, `pasillo`): cómo se crea cada escena y qué
  espera la autoprueba (`chequeosEsperados`). La autoprueba ya no tiene los
  valores de la escena de prueba escritos adentro.
- `EscenaPasillo`: cinco planos, un objeto (ID 1), cinco materiales,
  normales hacia adentro. Sección 2.4 × 2.4 m, boca a 2 m y fondo a 5 m de
  C. Medido: z_min = 2.900, D (mediana de z) = 4.092, z_min/D = 0.709,
  0 píxeles de fondo vacío.
- Por defecto arranca el pasillo; `--escena prueba` arranca la de v0.2.
  Autoprueba 6/6 en las dos.
- `--vista pieza` y `--orbita <grados>` dejan repetir las capturas.
  Capturas en `docs/img/`.

**Para pasar argumentos en Xcode:** Product → Scheme → Edit Scheme → Run →
Arguments → "Arguments Passed On Launch" → `+` → `--escena prueba`. En la
terminal: `open build/.../ReverspectiveLab.app --args --escena prueba`.

**Dónde está explicado:** PDF, capítulo "R13 — El pasillo y el catálogo de
escenas".

---

## R14 — Inversión por 1/z (v0.3)

**Qué se hizo**

- `EspacioInversion` (`distancia`, por defecto, o `inversoProfundidad`) en
  `ParametrosInversion`. En 1/z se usa la misma fórmula general sobre
  w = 1/z, con W = 1/mediana(z) y w_b = 1/mediana(z del objeto); luego
  z' = 1/w' y d' = z'/dot(r, adelante_C). El vértice sigue en su rayo.
- Pivotes en z con `Mediana` (`PivotesPorEspacio`). `GeometriaPieza.calcular`
  recibe `adelante`; `Paredes` no cambió.
- Recorte del lado cercano: w' ≥ 1/zMaxima (zMaxima = 15 m, far plane del
  visor 20) y z' ≥ 0.05·D.
- Panel: "Espacio: Distancia / 1/z". `--espacio 1/z` para capturas.
- Autoprueba nueva: la pieza en 1/z desde C = foto de color (0.00/255);
  7/7 en las dos escenas.
- 9 pruebas nuevas (40 en total). Coplanaridad: 1.7e-7 en 1/z contra 0.20 en
  distancia.

**Pasillo, s = 1, θ = 10°** (τ = 0.08; los % no dependen de θ):

| Espacio | Estrategia | % paredes | % recortados |
|---|---|---|---|
| Distancia | Global / Por objeto / Híbrida | 0.000 | 0.000 |
| 1/z | Global / Por objeto / Híbrida | 0.000 | 0.000 |

Las tres estrategias coinciden porque el pasillo es un solo objeto (su
pivote es el global). En la escena de prueba 1/z baja las paredes de
0.61 % a 0.07 % y los recortados de 1.23 % a 0 % (global, s = 1); tabla
completa en el PDF.

**Dónde está explicado:** PDF, capítulos "La matemática de la inversión" y
"R14 — Inversión por 1/z en el código".

---

## R15 — Documento literate y cierre (v0.3)

**Qué se hizo**

- `docs/literate/reverspective-v0.3.tex` completo: cómo leerlo (ruta de 30
  minutos y completa), el pipeline, un capítulo por hito (R11–R14), la
  matemática de los dos espacios, decisiones y desviaciones, pendientes y
  glosario con páginas. Se compila con `docs/literate/compilar.sh` (dos
  pasadas de XeLaTeX, sin avisos) y deja
  `docs/literate/reverspective-v0.3.pdf`, que no se commitea.
- El código del PDF se cita de los archivos reales con marcas
  `// lp> nombre` … `// lp< nombre` (ver Desviaciones).
- README: el pasillo, las capturas, los dos espacios, cómo elegir la escena
  y los créditos de las texturas.
- Verificación final, cada paso por separado: `xcodebuild clean build`,
  `swift test` (40 pruebas), autoprueba 7/7 en las dos escenas y la demo con
  la validación de Metal (API y GPU) activa, sin errores.

**Para Santiago**

- Leer primero el capítulo "Cómo leer este documento" del PDF.
- Probar la demo a mano (abajo, "Cómo correr la demo").
- Borrar el respaldo de R10 cuando ya no haga falta: `git stash list`,
  `git stash drop`.
- **Crear el tag** después de la prueba a mano, sobre `main` (no se creó ni
  se hizo push):

  ```sh
  git switch main
  git tag -a v0.3.0 -m "ReverspectiveLab v0.3.0

  Hitos: R10 orden (desplazar con Shift, tabla de atajos, piso de prueba
  de vuelta), R11 texturas (UV, mipmaps, anisotropía 8, sin sRGB), R12
  objeto separado de material, R13 pasillo y catálogo de escenas
  (--escena prueba), R14 inversión por 1/z (conserva los planos, recorte
  de lo cercano con zMax = 15 m), R15 documento literate, README y
  bitácora.

  Desviaciones: los fragmentos del PDF los extrae un script (listings no
  maneja Unicode con XeLaTeX); cuarta textura para el techo; sin esquema
  compartido de Xcode (xcshareddata está ignorado); argumentos --vista,
  --orbita y --espacio para capturas; la prueba del pivote en la híbrida
  usa un pivote igual al global; P sigue en el pivote de distancia;
  Untitled.swift entró y salió en commits seguidos; notas de
  investigación commiteadas; autoprueba extra de 1/z (7/7)."
  ```

**Dónde está explicado:** el PDF entero; las decisiones, en "Decisiones y
desviaciones".

---

## R16 — La homografía G0 → G1 (v0.4)

**Qué se hizo**

- `Core/Homografia.swift`: `PlanoPivote` (frontal a D de C, con giro e
  inclinación opcionales) y `Homografia`: `X' = C + Y/q`, `q = ℓ·Y + m`,
  `ℓ = (1+s)·n`, `m = −s`, con `n·Y = 1` el plano pivote. `matriz` es la 4×4
  del mundo para el shader (`T(C)·H·T(−C)`, su cuarta coordenada es q).
  `fugaFisica(direccion:)` lleva un punto de fuga a su lugar finito en G1, y
  `kPlanoDelInfinito` / `kPlanoDeFuga` dan los dos planos especiales.
- 10 pruebas nuevas (50 en total): rayos fijos, `s = −1` identidad, `s = 1`
  involución, igual a `invertirProfundidad` global, planos planos (también con
  el pivote inclinado), pivote fijo, `s = 0` aplasta, fugas físicas, paralelas
  al pivote sin fuga y la matriz igual a `aplicar`.

**Por qué importa.** La inversión global en 1/z de R14 no necesita fotos: es
una matriz. Con ella la malla original se puede transformar en la GPU.

---

## R17 — La pieza como malla (v0.4)

**Qué se hizo**

- `ModoVista.malla` ("Pieza (malla)" en el panel). `PiezaMalla.swift` con
  `MallaUniforms` (224 bytes, `static_assert` en el shader) y `vs_malla` /
  `fs_malla`. Reusa `dibujarObjetos`: mismas mallas, texturas y mipmaps.
- La posición sale **homogénea**: `vistaProyeccion · H·X`, sin dividir por q.
  La GPU interpola los atributos lineales en el espacio de recorte, que es
  una transformación lineal de G0, así que la textura sale bien sola. Un
  `[[clip_distance]] = q` recorta lo que no tiene imagen.
- Visibilidad por fragmento contra la foto de distancia (margen 2 %): solo se
  pinta lo que ve C.
- Luz pintada: `sombrear` en G0 con la cámara en C.
- Slider `s` de −1 a 1 (también en Pieza (foto)). Interruptores "Corrección q"
  y "Solo lo que ve C"; giro e inclinación del pivote. `--vista malla` y
  `--s` para capturas.
- Autoprueba nueva: la malla con s = 1 desde C = foto de color, **0.00/255**.
  8/8 en el pasillo.

**El problema que lo cambió.** La primera versión dividía por q en el vertex
shader e interpolaba `uv/q` y `1/q` (como decía R17.2). En el pasillo solo se
veía el fondo: la boca está a 2 m y el plano que se va al infinito, a
D/2 = 2.05 m. Los vértices de la boca tenían q < 0 y cada pared era un
triángulo que cruzaba el infinito. Ver "Desviaciones".

---

## R18 — Modo debug (v0.4)

**Qué se hizo**

- `Core/Guias.swift`: las escenas declaran `GuiasEscena` (aristas visibles y
  familias de paralelas). `CapaDebug` es una tabla de siete capas (nombre y
  color): fantasma de G0, aristas de G1, fugas físicas (cruz y aristas
  prolongadas), plano pivote, planos del infinito y de fuga, líneas de
  visión y correspondencias `p₀ → p₁`. `Guias.segmentos(capas:)` arma los
  segmentos en el mundo.
- `recortarSegmento`: una arista que cruza q = 0 pasa por el infinito en G1;
  se recorta en `q ≥ 0.15` antes de transformarla (en el pasillo, la boca).
- `Rendering/Lineas.swift` + `vs_linea` / `fs_linea`: segmentos con color
  por vértice, mezcla alfa y sin profundidad, encima de todo. El buffer se
  rehace solo cuando cambian s, el pivote o las capas.
- Panel: un toggle por capa (sale de la tabla). `--debug todo` para capturas.
- 4 pruebas nuevas (54 en total): el corte deja q = qMinimo; las aristas de G1
  del pasillo apuntan a la fuga física; la rejilla está en su plano; cada
  capa dibuja algo con su color.

---

## R19 — Mipmaps en la foto de color (v0.4)

**Qué se hizo**

- `fotos.color` se crea con mipmaps. `PasadaFotos.tomar` los genera con un
  blit (`generateMipmaps`) en el mismo command buffer, después de la pasada.
- `PiezaUniforms` (Swift y Metal, ahora 12 bytes) lleva `usarMipmaps`;
  `fs_pieza` elige entre un sampler con mipmaps lineales y anisotropía 8 y
  el lineal de antes.
- Panel: "Mipmaps en la foto" (en la vista Pieza (foto)).
- Desde C cada píxel de pantalla cubre uno de la foto y se usa el nivel 0:
  las autopruebas siguen en 0.00/255.

**Por qué (lo que dijo el profesor).** La ilusión vive de las líneas de la
textura. Cuando la pieza se ve de lado, las baldosas quedan apretadas y,
sin mipmaps, cada píxel lee una casi al azar: moiré justo en las líneas que
sostienen la perspectiva.

---

## R20 — Geometrías nuevas (v0.4)

**Qué se hizo**

- Cuatro escenas, cada una en su archivo y con las medidas y los valores
  esperados en el encabezado: `cubo` (caja de esquina sobre un piso),
  `calle` (nueve edificios, cada uno con su ID, con oclusión entre ellos),
  `esfera` (sobre un piso, delante de una pared) y `cara` (un relieve de
  cara delante de una pared: la ilusión de la cara hueca).
- `TexturasProcedurales`: nueve texturas pintadas en código (tabla
  `TexturaProcedural`, una función píxel → color por caso), con mipmaps de
  la GPU. Sin descargas ni créditos.
- `Construir`: planos, cajas, esferas, giros y `relieve` (una malla propia en
  el formato de `VerticeEscena`, para la cara).
- Cada escena declara sus guías del modo debug.
- Autoprueba nueva para todas las escenas: `z_min > D/2`. 9/9 en las seis.

**Medido (N = 1024)**

| Escena | z_min | D | z_min/D | Malla desde C |
|---|---|---|---|---|
| pasillo | 2.900 | 4.092 | 0.709 | 0.00/255 |
| prueba | 2.417 | 4.143 | 0.583 | 0.34/255 |
| cubo | 2.358 | 3.618 | 0.652 | 1.30/255 |
| calle | 3.867 | 6.121 | 0.632 | 2.05/255 |
| esfera | 3.100 | 5.200 | 0.596 | 0.01/255 |
| cara | 3.607 | 5.000 | 0.721 | 0.00/255 |

La diferencia de la malla sube en las escenas con oclusión (cubo, calle):
en los bordes donde un objeto tapa a otro, el filtro de visibilidad decide
por píxel de la foto y algunos píxeles del borde quedan del otro lado.

**Lo que se ve.** En la esfera y la calle, la pieza tiene huecos oscuros
donde C no ve nada (la pared detrás de la esfera, el piso detrás de los
edificios): no hay qué pintar ahí. Desde C no se notan, porque quedan
tapados. Orbitando, son la primera pista de que algo no cuadra.

---

## R21 — Medidor de ilusión (v0.4)

**La idea.** Ver G1 desde el visor V es ver G0 con la cámara `P' = P_V·H`.
Se busca el observador **rígido** (con el ojo de verdad: misma apertura, sin
sesgo) que mejor explica esa imagen de G0: un PnP resuelto con
Gauss-Newton amortiguado sobre los 6 grados de libertad de la pose. Su
posición es C' (θ' es su ángulo alrededor de P) y lo que queda sin explicar
es el **error de ilusión**.

**Qué se hizo**

- `Core/MedidorIlusion.swift` (en `Double`): `medir`, `barrido`, `thetaMax`,
  `visorOrbitado`. Dos arranques del ajuste (−θ y +θ); gana el de menor
  error.
- El ojo usa la convención de visión (x derecha, **y abajo**, z adelante).
  Con y arriba el giro tiene determinante −1 y el ajuste busca un
  observador reflejado (pasó en el prototipo del laboratorio web).
- La primera versión usaba la pose de la descomposición RQ de P' como
  respuesta y daba errores 10 veces mayores: la RQ "explica" parte del
  efecto corriendo el punto principal. Refinar la pose con el ojo de
  verdad lo corrige.
- Renderer: 20×20 muestras sacadas de las fotos (puntos que ve C, en
  cualquier escena). La medición y el barrido corren en una cola aparte; en
  Debug una medición tarda décimas de segundo.
- Panel: θ, θ', θ'/θ ("te sigue" si es negativo), error en grados y en
  píxeles, umbral elegible, θ_max y la curva del error contra θ.
- 5 pruebas nuevas (59 en total): sin error con s = −1 (θ' = θ) y en θ = 0;
  con s = 1, θ' < 0 y el error crece con |θ|; menos error con s = 0.5;
  θ_max es el primero que pasa el umbral y es simétrico.

**θ_max predicho (s = 1, umbral 1° de ángulo visual, imagen de 1024 px con
45° de apertura)**

| Escena | θ_max | θ' en θ = 10° | Error en θ = 10° |
|---|---|---|---|
| pasillo | ±7° | −10.2° | 1.44° (32.9 px) |
| calle | ±8° | −10.7° | 1.38° (31.3 px) |
| prueba | ±9° | −9.5° | 1.21° (27.5 px) |
| cubo | ±9° | −9.0° | 1.16° (26.5 px) |
| esfera | ±9° | −6.9° | 1.13° (25.8 px) |
| cara | ±11° | −2.9° | 0.99° (22.5 px) |

Lectura: en las escenas con mucha profundidad (pasillo, calle) la escena
gira casi tanto como el visor pero en sentido contrario (θ' ≈ −θ), y la
ilusión se rompe antes. En la cara, que es casi plana, el error es menor y
θ' es pequeño: la cara "sigue" poco. El umbral de 1° es una hipótesis; la
pregunta de investigación es justamente a qué θ lo reporta la gente.

---

## R22 — Cierre (v0.4)

- README: qué hay de nuevo en v0.4, las capturas (pasillo como malla con el
  punto de fuga físico; las cuatro geometrías), los argumentos nuevos y la
  estructura.
- Bitácora: la demo de v0.4 y el comando del tag.
- Verificación: `swift test` (59), `xcodebuild` limpio en Debug y Release,
  autoprueba 9/9 en las seis escenas y sin errores de validación de Metal.
- **Pendiente de revisar a mano:** la sección "Medidor de ilusión" del panel
  (la curva de Swift Charts). Compila y los valores salen bien por consola,
  pero queda más abajo en el formulario y las capturas automáticas no
  llegaron hasta ella.

---

## R23 — Pasada de interfaz (v0.4)

Pedido: el panel "se movía" con los números, mostraba demasiado a la vez,
las miniaturas tapaban la ilusión y el selector de espacio sobraba.

**Diagnóstico**

- Los números iban dentro de los títulos (`"s = 1,00"`): cada cifra cambiaba
  el ancho de la fila. Y había filas que aparecían o desaparecían según la
  vista (la sección Malla, θ′/θ, s_orden): todo lo de abajo saltaba.
- Todo tenía el mismo peso: lo que se toca a cada rato (vista, s) competía
  con lo que es para revisar (pivotes, % recortados, autoprueba).
- Las miniaturas, de 160 pt, ocupaban la parte de abajo del visor, sobre la
  pieza.

**Qué se hizo**

- **Barra de herramientas:** selector de escena (cambio en vivo: la vista
  Metal se recrea con `.id(escena)`, con un aviso mientras se toman las
  fotos), vista (⌘1/⌘2/⌘3), Ir a C (⌘0), reiniciar órbita, Fotos de C (⇧⌘F) e
  inspector (⌥⌘I).
- **Indicador sobre el visor** (`IndicadorVisor`): θ, θ′ y una píldora con el
  estado de la ilusión (`EstadoIlusion`: se sostiene, se rompe, cuadro
  plano, escena real). Es lo que se mira mientras se orbita.
- **Inspector de ancho fijo** (`.inspector`, 320 pt): Inversión (s), Medidor
  y Capas arriba; "Ajustes avanzados" y "Diagnóstico" plegados (se recuerda
  si están abiertos). Lo que no aplica a la vista activa se desactiva, no
  desaparece.
- **Componentes** (`Componentes.swift`): `ValorNumerico` (columna de ancho
  fijo, dígitos tabulares, sin "−0,0"), `FilaDeslizador`, `FilaDato`,
  `PildoraIlusion`.
- **Sin selector de espacio:** la pieza invierte en 1/z. La autoprueba que
  antes revisaba "1/z desde C" ahora revisa el otro espacio (distancia), así
  los dos siguen cubiertos. `--espacio Distancia` para comparar.
- **Fotos de C** apagadas por defecto y más chicas (120 pt); `--fotos` al
  arrancar.
- Ventana de 1440 × 900 que no crece sola (`.windowResizability(.contentMinSize)`):
  al recrear la vista Metal la ventana se agrandaba más allá de la pantalla.

**Verificado:** Debug y Release sin advertencias, `swift test` (59), 9/9 en
el arranque, cambio de escena en vivo (pasillo → cubo, con su autoprueba y
el visor de vuelta en C).

---

## R24 — Recortar la interfaz (v0.5)

La interfaz de v0.4 tenía un control por cada hito. Quedó en lo que se usa:

- **Vista: Escena / Pieza** (⌘1, ⌘2). La pieza es la malla.
- **Inspector en tres secciones:** Inversión (`s`), Medidor y Capas.
- **Capas: de 7 a 4.** `TrazoDebug` (núcleo) son las siete cosas que se
  dibujan, cada una con su color; `CapaDebug` es la tabla de lo que ve el
  usuario, y cada capa es una lista de trazos: G0 · G1 y sus fugas · Planos
  (pivote, infinito y fuga) · Rayos de C (líneas de visión y
  correspondencias). Prueba nueva: entre las cuatro capas están todos los
  trazos (60 pruebas).
- **Autoprueba y pivotes** en "Ayuda → Autoprueba…" (⇧⌘A), una ventana
  aparte. El estado pasó de `ContentView` a la `App` para que lo compartan
  las dos ventanas.
- **La curva del medidor:** barrido de 1° en 1° (el panel y la consola dicen
  ±7° en el pasillo), el "30" del eje visible (`AxisMarks(preset: .aligned)`)
  y sin el aviso de Charts: venía de las etiquetas por defecto de los ejes;
  con `AxisValueLabel(anchor: .top/.leading)` declarados a mano y las
  unidades en un rótulo encima, ya no sale (R21.3 resuelto).

**Lo que salió del panel y cómo volver a verlo**

| Qué | Hito | Cómo verlo ahora |
|---|---|---|
| Pieza (foto): la foto de C pegada sobre una rejilla, T0 → T1 | R4–R14 | `--vista foto` (el indicador dice "foto pegada (v0.3)") |
| Espacio de inversión (Distancia / 1/z) | R14 | `--espacio Distancia` |
| Estrategia y s_orden de la foto, paredes (resaltar, τ, traseras) | R6–R9 | con `--vista foto`; los controles ya no están (vuelve la estrategia con R26) |
| Corrección q | R17 | `--sin-correccion-q` |
| Solo lo que ve C | R17 | `--sin-visibilidad` |
| Mipmaps en la foto | R19 | `--sin-mipmaps` |
| Giro e inclinación del plano pivote | R17 | fuera hasta v0.6 (otras funciones G0 → G1) |
| Diagnóstico (pivotes, % paredes, recortados) | R5 | Ayuda → Autoprueba… (pivotes); los % eran de la pieza de la foto |

El código de la pieza de la foto se conserva: lo usan las autopruebas (la
pieza desde C en los dos espacios) y es la base de la comparación de v0.3.
## R25 — Bordes limpios (v0.5)

Pedido: al orbitar la malla, los bordes donde un objeto tapa a otro salían
en escalera, y el contorno de la cara también.

**Diagnóstico**

- `fs_malla` decidía la visibilidad con **un** píxel de la foto de
  distancia: sí o no. Cada píxel de la foto es un escalón, y orbitando la
  malla esos escalones se ven grandes (un píxel de la foto cubre 2 o 3 del
  visor).
- La cara salía de una rejilla cuadrada de 64 × 80 celdas, quitando las
  celdas con el centro fuera del óvalo: el contorno era el borde de las
  celdas.

**Qué se hizo**

- **Visibilidad suave (R25.1).** `fraccionVisible` (Shaders.metal) compara
  la distancia del punto con 2×2 píxeles vecinos de la foto y promedia las
  **respuestas** (1 = C lo ve, 0 = no; un píxel de fondo cuenta como 0) con
  pesos bilineales: un PCF como el de las sombras. La fracción sale en el
  alfa y el pipeline de la malla tiene `isAlphaToCoverageEnabled`: con el
  MSAA de 4 muestras del visor, alfa ½ pinta 2 de 4 muestras. No hay mezcla
  alfa, así que no importa el orden de los objetos y el z-buffer sigue
  funcionando por muestra. `isAlphaToOneEnabled` deja alfa 1 en lo que se
  pinta (si no, la ventana se trasluce en los bordes). Con "Solo lo que ve
  C" apagado no hay prueba y el alfa es 1 (no se probó en la app: en esta
  rama no hay argumento para apagarlo).
- **Bilineal 2×2 y no promedio plano 3×3.** Se probaron los dos en el cubo
  (orbitado 20°). El 3×3 plano dejaba el borde granulado (el
  alpha-to-coverage convierte cada fracción en un patrón de muestras, y
  con 3×3 hay muchas fracciones intermedias en una franja ancha) y comía la
  superficie junto a lo que la tapa: en el centro del píxel vecino a un
  borde la respuesta es 6/9, nunca 1. El bilineal da exactamente la
  respuesta de antes en el centro de cada píxel de la foto y una rampa de 0
  a 1 entre centros: el escalón se vuelve una rampa de un píxel de la foto.
- **La cara en rejilla polar (R25.2).** `Construir.relievePolar`: 64 anillos
  × 256 sectores sobre el disco unidad, el último anillo justo en r = 1 (el
  contorno es un polígono de 256 lados sobre el óvalo, lados de ~1.8 cm, ~6
  píxeles de la foto). Un solo vértice en el centro, cerrado con un abanico:
  sin triángulos degenerados ni normales NaN, y con un vértice sobre el eje
  de C para la autoprueba de la distancia del centro. Normales por
  diferencias finitas en x e y (en r, θ la derivada en θ se anula en el
  centro). UV = ((x + 1)/2, (1 − y)/2), la convención de `pintarPiel`.
  `Construir.relieve` (cuadrada) se queda; las dos comparten `mallaPropia`.

**Medido (N = 1024, Debug con la capa de validación de Metal, sin errores)**

| Escena | Malla desde C antes | después | Autoprueba |
|---|---|---|---|
| pasillo | 0.00/255 | 0.00/255 | 9/9 |
| prueba | 0.34/255 | 0.34/255 | 9/9 |
| cubo | 1.30/255 | 1.30/255 | 9/9 |
| calle | 2.05/255 | 2.05/255 | 9/9 |
| esfera | 0.01/255 | 0.01/255 | 9/9 |
| cara | 0.00/255 | 0.00/255 | 9/9 |

Desde C no cambia nada, como se esperaba: cada fragmento cae en el centro
de un píxel de la foto y el peso bilineal es todo de ese píxel. (Con el 3×3
plano el cubo daba 1.23/255 y la cara 0.02/255.) La distancia del centro de
la cara pasó de 3.6116 a 3.6107 (esperado 3.6100): el abanico deja la nariz
un poco más fiel cerca del eje.

**Capturas** (vista malla, `--orbita 20 --s 1`, mismas poses; recorte del
visor a 900 px): `docs/img/r25-cubo-antes.png` / `r25-cubo-despues.png`,
`r25-esfera-antes.png` / `r25-esfera-despues.png`, `r25-cara-antes.png` /
`r25-cara-despues.png`. Y dos acercamientos ×2 del borde, donde la escalera
se ve mejor: `r25-cubo-detalle-{antes,despues}.png` (el piso contra la cara
oscura del cubo) y `r25-esfera-detalle-{antes,despues}.png` (el borde
derecho de la esfera contra la pared).

**Lo que queda.** Sigue un parche rayado en el piso junto a la base del
cubo (en las dos capturas, antes y después). No se investigó; la sospecha
es piso visto muy de lado, donde la distancia cambia más que el margen de
2 % de un píxel de la foto al siguiente y la prueba alterna. No es un borde
de oclusión; no se tocó.

---

## R26 — Una homografía por objeto (v0.5)

**La idea.** En 1/z, la fórmula general de R7 para el objeto b es afín en
w = 1/z: `w' = A_b − s·w`, con `A_b = W + (W − w_b)·s_orden + w_b·s`. Eso es
una homografía con `ℓ_b = A_b·adelante` y `m = −s`. Las tres estrategias son
homografías; la por objeto y la híbrida tienen una por objeto.

**Qué se hizo**

- `Homografia` guarda su última fila (ℓ, m) en vez de calcularla de un
  plano: `Homografia.deObjeto` arma la de un objeto con `s_orden` y
  `s_relieve` aparte.
- `TransformacionEscena` (núcleo): la homografía de cada objeto y de qué
  objeto es un punto (se proyecta a la foto de ID de C). Es un valor sin
  Metal: va a la cola del medidor sin carreras.
- La malla sube la matriz de cada objeto antes de dibujarlo
  (`dibujarObjetos(…, antesDeCadaObjeto:)`). El medidor y las guías
  transforman cada punto con la homografía de su objeto (la misma familia de
  paralelas puede tener una fuga física por objeto).
- **Estrategia** en la sección Inversión (Global / Por objeto / Híbrida) y
  `s_orden` (activo solo en la híbrida).
- R26.5: `--s-objeto piso=-1,pared=0` da a un objeto su propio `s` de relieve
  sin cambiar el orden entre objetos (el experimento de "mandar el suelo
  hacia atrás"). `--estrategia "Por objeto"` para capturas.
- La consola de Debug imprime θ_max de las tres estrategias al arrancar.
- 7 pruebas nuevas (66): la de cada objeto coincide con `invertirProfundidad`
  en las tres estrategias; la global es la misma para todos; cada objeto
  queda quieto en su pivote; el ID sale de la foto; cada punto usa la de su
  objeto; medir por punto da lo mismo que con una H.

**Primera medida (cubo, s = 1, umbral 1°)**

| Estrategia | θ_max | θ' en θ = 10° | Error en θ = 10° |
|---|---|---|---|
| Global | ±9° | −9.0° | 1.16° |
| Por objeto | ±10° | −9.5° | 1.06° |
| Híbrida (s_orden = 0.5) | ±10° | −9.2° | 1.03° |

---

## R27 — Experimento: registrar lo que reporta una persona (v0.5)

**Qué se hizo**

- `Core/RegistroExperimento.swift`: el formato de `respuestas.txt` (texto
  plano, tabuladores, `#` para comentarios, `-` para lo que falta, `inf` si el
  medidor no predice ruptura en ±30°). Leer reporta las líneas malas con su
  número sin perder las buenas. 6 pruebas nuevas.
- `App/Experimento.swift`: el archivo en la carpeta de documentos de la app,
  la ventana **Experimento** (⌘E: alias, ojos, notas, lo que se registraría,
  las últimas filas, la ruta, "Abrir en el editor", "Mostrar en Finder",
  "Completar predicciones de esta escena") y el comando **Registrar ruptura**
  (⌘R) en el menú Experimento.
- Cada fila lleva el θ del visor (con signo), la fuente (`cabeza` si R28 está
  siguiendo, `orbita` si no) y, del medidor con la estrategia y el umbral
  actuales, el θ_max del mismo lado y el error en ese θ.
- Arreglo de arranque: la ventana principal se presenta siempre
  (`.defaultLaunchBehavior(.presented)`) y las auxiliares no se restauran
  solas. Si la app se cerraba con solo la Autoprueba abierta, al reabrir no
  aparecía el visor.

**Dónde queda el archivo:**
`~/Library/Containers/devplaceholder.YC8Z9TK5.ReverspectiveLab/Data/Documents/ReverspectiveLab/respuestas.txt`
(la ventana muestra la ruta exacta, que depende del identificador de la app).

**Protocolo sugerido (piloto)**

1. Abrir la escena y la estrategia; Pieza (⌘2); Ir a C (⌘0). Si hay webcam,
   Seguir cabeza (⇧⌘C) y Centrar (⌥⌘C) con la persona frente al centro.
2. Experimento (⌘E): alias (`obs01`…), ojos (tapar uno o no).
3. La persona se mueve despacio hacia un lado; cuando dice "se rompió", ⌘R.
   Volver a C y repetir hacia el otro lado. Tres veces por lado.
4. Repetir con las otras estrategias y escenas. El archivo se puede editar a
   mano; las filas a mano llevan `-` en las predicciones y se completan con
   "Completar predicciones de esta escena".

**Verificado:** una ruptura registrada con un disparador temporal (no
commiteado) en el pasillo, Por objeto, θ = 9°: la fila salió con θ_max
predicho 7° y error 1.30°. El archivo de esa prueba se borró. `swift test`:
84 con R28 integrado.

**La tabla teórica: θ_max por escena y estrategia** (s = 1, umbral 1°,
híbrida con s_orden = 0.5; la consola de Debug la imprime al arrancar)

| Escena | Global | Por objeto | Híbrida |
|---|---|---|---|
| pasillo | ±7° | ±7° | ±7° |
| prueba | ±9° | ±5° | ±9° |
| cubo | ±9° | ±10° | ±10° |
| calle | ±8° | ±4° | −9° / +8° |
| esfera | ±9° | ±10° | ±12° |
| cara | ±11° | > 30° (ver abajo) | ±14° |

El pasillo es un solo objeto: las tres estrategias son la misma. En la
prueba y la calle, Por objeto rompe antes: cada objeto se separa de sus
vecinos (las paredes de R6). **Cuidado con la cara en Por objeto:** θ_max
> 30° no es una ilusión más fuerte. En θ = 10° da θ' = +10.1°: la escena **no
te sigue**. La pared es plana y gira sobre su propio pivote, así que casi no
se mueve, y como ocupa la mayoría de las muestras el medidor ve una escena
rígida normal. Para el análisis, θ_max tiene que leerse junto con el signo
de θ'/θ: solo cuenta como ilusión cuando θ'/θ < 0.

---

## R28 — Seguir la cabeza (v0.5)

**Qué.** Con **Seguir cabeza** (⇧⌘C) la webcam encuentra la cara y el visor
orbita alrededor de P con la cabeza: θ del visor = θ de la cabeza, y lo
mismo con φ (ganancia 1). Es la forma natural de ver una reverspectiva:
moverse frente a ella, no arrastrar con dos dedos. Y es la fuente
`cabeza` del registro del experimento (R27 lee `EstadoVisor.seguirCabeza`).

**Cómo**

- `Core/PoseCabeza.swift` (probado): del rectángulo de Vision (normalizado,
  origen abajo a la izquierda) a la posición de la cabeza con un modelo
  pinhole, y de ahí a θ y φ.
  - Focal en anchos de imagen: `f = 0.5 / tan(apertura/2)`. Con la
    apertura horizontal supuesta de **65°**, f = 0.785.
  - Distancia: `z = 0.14 m · f / ancho` (cara media de **14 cm**). Una cara
    que ocupa el 20 % del ancho está a 0.55 m.
  - Desplazamiento: `x = u·z/f` con u la distancia del centro de la cara al
    centro de la imagen, en anchos (la coordenada vertical se divide por el
    aspecto, porque Vision la normaliza al alto).
  - θ = atan2(x, z) y φ = elevación sobre el plano horizontal: la misma
    convención que `Camara.orbitar`. Los ángulos no dependen del ancho de
    cara supuesto (z se cancela); la apertura sí: si es otra, la ganancia
    cambia, no el signo.
  - **Signo.** Ejes de la pantalla con x a la derecha **del observador**.
    La imagen cruda de la webcam no es espejo: tu derecha cae a la
    izquierda de la imagen, así que x = −x_imagen. Si la conexión entrega
    la imagen espejada (`isVideoMirrored`), no se invierte. Así, moverte a
    tu derecha da θ > 0, igual que θ en la app (+X alrededor de P, C en +Z)
    y el visor se va a la derecha. Hay una prueba que compara los dos signos.
- `Core/FiltroUnEuro.swift` (Casiez et al., 2012), uno por eje, con
  corte mínimo 0.8 Hz, β = 0.1 (para grados) y corte de la derivada 1 Hz.
  Quieto suaviza mucho; rápido casi no: en una rampa de 10°/s queda menos de
  1.5° detrás, menos de 0.6 veces lo que queda un pasa-bajos fijo.
- `Input/SeguidorCabeza.swift`: `CapturaCaras` corre en su propia cola
  (`nonisolated`, fuera del MainActor): sesión de AVFoundation a 640×480,
  `VNDetectFaceRectanglesRequest` a lo más 30 veces por segundo, la cara
  más grande. `SeguidorCabeza` (MainActor, `@Observable`) filtra, calibra y
  mueve el visor con `EstadoVisor.orbitarA(theta:phi:)`, que reutiliza la
  órbita del medidor (`MedidorIlusion.visorOrbitado`) y conserva el radio.
- Permiso: `NSCameraUsageDescription` (en el Info.plist generado) y el
  entitlement `com.apple.security.device.camera` del sandbox, en Debug y
  Release. Sin decidir, se pide con `AVCaptureDevice.requestAccess`;
  negado o restringido, el botón vuelve a apagado y el indicador dice cómo
  activarlo (Ajustes del Sistema → Privacidad y seguridad → Cámara).
- Interfaz: `EstadoCamara` es la tabla de estados (apagada, pidiendo
  permiso, sin permiso, sin cámara, buscando cara, siguiendo) con su texto,
  símbolo y color. El indicador del visor muestra una píldora de ancho fijo
  en una segunda fila, solo con el seguidor encendido o con un problema:
  debajo, así no mueve la fila de θ. El inspector no cambia.

**Calibrar.** Al encontrar la cara por primera vez después de encender, el
seguidor se centra solo (θ = φ = 0 donde estás) y el visor salta a la línea
de C. **Centrar** (⌥⌘C) vuelve a tomar tu posición como cero. Esto absorbe
la webcam arriba de la pantalla (un sesgo de varios grados en φ) y no estar
sentado justo enfrente.

**La cabeza contra el trackpad.** Mientras hay una cara, cada cuadro pone el
visor donde dice la cabeza: un giro con dos dedos se pisa al cuadro
siguiente, y un desplazamiento se deshace (el visor vuelve a mirar a P). El
zoom sí funciona: se conserva el radio. Sin cara, el visor se queda donde
está y el trackpad vuelve a mandar. Se eligió así para no tocar el Renderer
(los gestos viven ahí) y porque dos fuentes de órbita a la vez falsearían θ
en el registro.

**Limitaciones**

- La profundidad con una sola webcam es aproximada: depende del ancho de
  cara supuesto (14 cm; una cara de 12 o 16 cm da ±14 % de distancia). θ y
  φ no dependen de eso, pero sí de la apertura supuesta (65°: macOS no la
  expone, `videoFieldOfView` solo existe en iOS).
- Ganancia 1 sobre ángulos: el visor orbita alrededor de P lo mismo que la
  cabeza alrededor del centro de la pantalla, aunque el radio de la órbita
  (unidades de la escena) no sea la distancia real a la pantalla.
- **El casco (VR) queda como trabajo futuro.** Ojo con la visión estéreo:
  con dos ojos, la disparidad dice la profundidad real de la pieza y tiende
  a romper la ilusión de cerca; con un ojo, solo quedan las pistas de la
  perspectiva. Vale la pena comparar en el experimento (columna `ojos` de
  R27: uno contra dos).

**Verificado:** `swift test` (78: 12 nuevas), Debug y Release sin
advertencias, el entitlement y el texto del permiso en la app compilada, y
el arranque con la autoprueba en ✓ y el botón en la barra.

**Pendiente: probar en vivo con la cámara** (Santiago): aceptar el permiso,
mover la cabeza a tu derecha y ver que el visor orbita a la derecha (θ > 0
en el indicador), Centrar, tapar la cámara (buscando cara) y negar el
permiso (Ajustes del Sistema) para ver el aviso.

---

## R29 — La cabeza traslada el visor, y en la pieza al revés (v0.5)

**Qué pidió Santiago después de probar R28 con la cámara.**

1. **El signo depende de la vista.** A la izquierda de un pasillo uno espera
   ver más chico el muro izquierdo (lo ve de canto). En la escena (G0) eso
   pasa si el visor va al mismo lado que la cabeza: como estaba. En la
   pieza (G1) la profundidad está al revés, así que el visor tiene que ir al
   lado **contrario**.
2. **Trasladar, no orbitar.** El efecto se ve mejor cuando la persona camina
   paralela a la pieza, sin girar. El visor se mueve en x e y y no rota.

**Cómo**

- `ModoVista.signoCabeza` es la tabla: escena `+1`; pieza (malla y foto)
  `−1`. `--cabeza-sin-invertir` deja `+1` en todas, para comparar en la
  prueba con personas.
- **La pantalla es una ventana.** `Core/Camara.swift` gana `Ventana`: un
  rectángulo fijo, perpendicular al eje de C y centrado en P, del tamaño
  que ve el visor a su profundidad. Con ventana, la cámara mira
  perpendicular a ella (no a su centro) y la proyección se **descentra**
  (`matrix4x4Frustum`, off-axis): los bordes de la imagen son los del
  rectángulo vistos desde el ojo, por semejanza de triángulos. Es la
  "realidad virtual de pecera" (*fish-tank VR*): moverse cambia qué parte
  del mundo cae en la ventana, pero la ventana no se mueve ni gira. Con el
  ojo centrado da la misma imagen que la cámara de antes (prueba
  `ventanaCentradaEsLaCamaraNormal`), así que encender el seguidor no salta.
- `EstadoVisor.trasladarA(theta:phi:)` reemplaza a `orbitarA`: el ojo
  queda a `x = signo · D · tan θ` y `y = signo · D · tan φ` sobre la
  ventana, con D la profundidad actual del visor sobre el eje de C (el zoom
  sigue mandando). La ganancia sigue siendo 1 en ángulo.
- **El medidor recorre el mismo camino.** `MedidorIlusion.Trayectoria`
  (órbita | traslación) y `visorTrasladado`. La curva y θ_max del panel
  usan la traslación mientras se sigue la cabeza y la órbita con el
  trackpad, así que la predicción que va a `respuestas.txt` corresponde a
  cómo se movió la persona. θ es el ángulo del ojo visto desde P.
- Un gesto del trackpad quita la ventana (orbitar con ella puesta
  mezclaría dos cámaras). Apagar el seguidor vuelve a la órbita en θ = 0.
- `--cabeza-simulada 10` pone el visor donde lo dejaría una cabeza a 10°,
  sin cámara: sirve para capturas y para revisar el signo.

**θ_max por los dos caminos** (s = 1, umbral 1°, consola de Debug):

| Escena | Órbita | Traslación |
|---|---|---|
| pasillo | ±7° | ±8° |

Trasladarse rompe un poco más tarde: a igual θ el ojo está más lejos de P
(D / cos θ) y gira menos respecto a la pieza.

**Qué se ve** (cabeza simulada a −12°, a la izquierda): en la escena el
visor va a la izquierda y el muro izquierdo se ve de canto; en la pieza el
visor va a la derecha (θ = +12° en el indicador) y el muro izquierdo
también se ve más chico. Es lo que se pidió.

**Ojo al registrar.** θ en `respuestas.txt` es el del **visor**, no el de la
cabeza: en la pieza tienen signos contrarios. Así se compara con la
predicción del medidor, que es del visor.

**Pendiente (Santiago):** probarlo en vivo, y si el signo de la pieza no
convence, comparar con `--cabeza-sin-invertir`.

---

## R30 — Oclusión original (v0.6)

**Qué.** Santiago notó en v0.4 que en el cubo, la cara y la esfera "el plano
del suelo o de la pared tapan la figura". Es la inversión: lo lejano (el
piso) queda más cerca del visor que lo cercano (el cubo). Una pieza física
haría lo mismo. La idea de Santiago (requisitos v0.6, que él escribió como
"v0.4" sobre la base de v0.3): que el z-buffer use la profundidad de la
**escena** y no la de la pieza. En el inspector, sección **Oclusión**:
Física / Original.

**Cómo**

- `Core/Oclusion.swift`: el `enum Oclusion` y `profundidadNormalizada`
  (`0.001 + 0.998 · saturate((d − dMin)/(dMax − dMin))`), con pruebas:
  monótona, siempre en (0, 1), extremos en los márgenes y sin dividir por
  cero con un rango vacío.
- `fs_malla_original` (Shaders.metal) devuelve un struct con
  `[[color(0)]]` y `[[depth(any)]]`: el color de siempre y, como
  profundidad, la distancia a C del punto **de G0** (`in.g0`, que la malla
  ya trae interpolado bien), normalizada con el rango de las fotos.
- **`[[depth(any)]]` y el early-z.** Normalmente la GPU prueba la
  profundidad *antes* de correr el fragment shader y se salta los
  fragmentos tapados (early-z). Si el shader escribe la profundidad, la GPU
  no la conoce hasta que el shader termina: tiene que correrlo siempre.
  Por eso la oclusión original es **otro pipeline** y la física sigue con
  `fs_malla` tal cual: no paga ese costo y queda idéntica a v0.5.
  `PiezaMalla` pasó de `enum` con funciones estáticas a una clase que
  guarda los dos pipelines (una tabla `Oclusion → pipeline`).
- `MallaUniforms` gana `dMin` y `dMax`: de 224 a 240 bytes, los dos lados
  en el mismo commit, con `static_assert` en Metal y `assert` en Swift.
- `colorMalla` es lo común a los dos fragment shaders (sombrear y medir
  qué fracción ve C); cada uno decide si descarta.

**Qué se ve** (cubo, órbita 25°): con Física el piso invertido corta el
cubo en diagonal; con Original el cubo queda entero por delante.

| Física | Original |
|---|---|
| ![física](img/r30-oclusion-fisica.png) | ![original](img/r30-oclusion-original.png) |

θ, θ′, el medidor y las guías no cambian al alternar: son geometría, no
dibujo.

**Observación (R17.8 del documento).** El documento preveía que con la
rejilla las paredes entre objetos interpolarían `d` y quedarían a una
profundidad intermedia. En la malla no hay paredes: cada fragmento calcula
su propia `d` desde su punto de G0, así que la profundidad es exacta.
Lo que sí se nota es la autoprueba desde C: con Física la diferencia con la
foto es 1.29/255 y con Original 0.03/255. En los bordes del cubo, el PCF
deja medio visibles a la vez el borde del cubo y el piso de al lado; con
Física gana el piso (en G1 está delante), con Original el cubo, como en la
foto.

---

## R31 — Ver y medir los huecos (v0.6)

**Qué.** Al moverse se ven zonas que C nunca vio: el piso detrás del cubo,
la pared detrás de la esfera. En la malla eso no se tapa con paredes
estiradas (como en la rejilla de v0.3): el filtro de visibilidad las
descarta y queda el fondo. **Ver huecos** las pinta de magenta y **Medir**
dice qué parte de la pieza en pantalla son.

**Cómo**

- **Hueco = geometría que cae dentro de la foto de C, sin nada visible
  encima.** `fs_hueco` pinta de magenta toda la malla que cae dentro de la
  foto (lo de afuera no es pieza: C nunca apuntó ahí), **antes** de la
  pieza y con un depth state que no prueba ni escribe. Después la pieza
  normal pinta encima lo que C sí vio. El magenta que sobrevive es el
  hueco. No hace falta que la pieza escriba otra profundidad: funciona
  igual con las dos oclusiones.
- Con Ver huecos el fondo del visor pasa a un gris (56, 56, 61) distinto
  del fondo de siempre y del negro de las miniaturas (R31.2).
- **Medir** (`Renderer.medirHuecos`): dibuja lo que ve el visor en una
  imagen de 512 de alto (el ancho sale del aspecto del visor), **sin MSAA**
  y en RGBA, espera a la GPU y cuenta en la CPU
  (`Huecos.porcentaje`, probado: magenta exacto sobre lo que no es fondo).
  Sin MSAA no hay bordes mezclados que no sean ni magenta ni fondo. El panel
  muestra el % y en qué θ se midió.
- Aproximado en los bordes: con MSAA, el borde de lo visible se mezcla con
  el magenta de atrás (una franja de un píxel).

**Cuánto crece con θ** (órbita, s = 1, estrategia global; consola de Debug,
igual con las dos oclusiones):

| θ | 0° | 10° | 20° | 30° |
|---|---|---|---|---|
| cubo | 0.1 % | 1.6 % | 3.1 % | 4.6 % |
| esfera | 0.0 % | 3.9 % | 7.8 % | 12.0 % |

El 0.1 % del cubo en θ = 0 es el borde de visibilidad (la rampa del PCF de
R25), no un hueco de verdad.

| Cubo, 25°, original | Esfera, 25°, original |
|---|---|
| ![cubo](img/r31-huecos-cubo.png) | ![esfera](img/r31-huecos-esfera.png) |

---

## R32 — Capas por objeto (v0.6)

**Qué.** Rellenar los huecos con geometría de verdad: el piso debajo del
cubo, la pared detrás de la esfera, el edificio detrás de otro. Toggle
**Capas por objeto**, solo habilitado con oclusión **Original**.

**Por qué solo con la original.** La inversión reordena cada rayo de C: el
piso escondido debajo del cubo queda en G1 **más cerca** de C que el cubo.
Con la oclusión física, desde C taparía al cubo. Una pieza que se pueda
construir no puede tener superficies escondidas; en pantalla sí, porque con
la oclusión original el z-buffer ordena como la escena y el cubo gana.
Volver a Física apaga las capas (`EstadoVisor.opcionesMalla`, `didSet`) y
el pie del panel dice por qué.

**Cómo (sobre la malla).** En la rejilla de v0.3 una capa era una foto
completa con su propia rejilla. En la malla el color ya sale de las
texturas de cada objeto: lo único que cambia es **con qué foto de
distancia se compara cada objeto** en el filtro de visibilidad.

- `dibujarObjetos(…, soloObjeto:)` y `PasadaFotos.tomar(…, soloObjeto:)`:
  la foto de un objeto solo, como si los demás no existieran.
- `CapasPorObjeto` toma todas en un command buffer, espera a la GPU y se
  queda **solo con la foto de distancia** de cada una (el color, el ID y la
  profundidad se botan: eran el 75 % de la memoria). También calcula el
  rango de distancias de **todas** las capas para la profundidad de la
  oclusión original (en la calle pasa de 9.43 a 10.90 m: lo escondido
  está más lejos que lo visible).
- `VisibilidadC.capas` y, en `PiezaMalla.dibujar`, antes de cada objeto se
  enlaza su foto en la textura 1 en vez de la combinada.
- Los pivotes, las homografías, el medidor y las guías siguen saliendo de
  la foto combinada: la geometría visible es la misma con o sin capas.
- Se crean la primera vez que se encienden (`lazy`).

**Costo** (Debug, con la validación de Metal, N = 1024):

| Escena | Objetos | Memoria de GPU | Tiempo |
|---|---|---|---|
| cubo | 2 | 8 MB | 67 ms |
| calle | 10 | 40 MB | 359 ms |

Con las fotos completas eran 155 MB y 1.7 s en la calle. Se toman una vez:
no hay nada que recalcular al mover `s` (la malla se transforma en la GPU),
así que el límite de 150 ms de R19.8 del documento no aplica.

**Huecos a 20°** (autoprueba, órbita, oclusión original):

| Escena | Sin capas | Con capas |
|---|---|---|
| cubo | 3.1 % | 0.0 % |
| esfera | 7.8 % | 0.0 % |
| calle | 10.9 % | 0.2 % |

Desde C, con capas, la malla sigue siendo la foto (0.03/255 en el cubo):
lo escondido queda detrás de lo visible y no se filtra encima.

| Cubo | Esfera | Calle |
|---|---|---|
| ![cubo](img/r32-capas-cubo.png) | ![esfera](img/r32-capas-esfera.png) | ![calle](img/r32-capas-calle.png) |

**Limitaciones**

- Las capas rellenan lo que **otro** objeto tapa, no lo que ningún rayo de
  C toca: en la calle siguen en magenta las caras laterales de los
  edificios (C no las ve ni con el edificio solo), y en el cubo sus caras
  de atrás.
- El borde de la esfera vista de lado se ve dentado: es el borde de
  visibilidad de R25 a ángulo rasante (una franja de un píxel de la foto,
  estirada). Ya estaba; sin capas quedaba contra el magenta y con capas
  queda contra la pared.

---

## R33 — Cierre de v0.6

- Documento literate: capítulo nuevo "Oclusión original y capas (v0.6)",
  con el argumento de por qué las capas no pueden existir en una pieza
  física y los fragmentos `profundidad-normalizada`, `fs-malla-original`,
  `fs-hueco` y `autoprueba-capas`. Compila con `docs/literate/compilar.sh`.
- README: sección de v0.6 con las cuatro capturas, la cabeza que traslada
  (R29) y los argumentos nuevos.
- Verificación final: `xcodebuild clean build` en Debug y Release sin
  advertencias, `swift test` con 92 pruebas, y la autoprueba en **12/12**
  en las seis escenas (prueba, pasillo, cubo, calle, esfera, cara), sin
  errores de la validación de Metal. Los chequeos nuevos: la malla desde C
  con oclusión original, con original y capas, y "menos huecos con capas".

**Tags.** Creados y publicados el 2026-12-01, después de que Santiago
probó a mano la cámara en vivo (R29: el signo en la pieza y la traslación
se ven bien). `v0.5.0` apunta a `0692e6a` (el merge de R29) y `v0.6.0` a
`c233eb6` (el merge de R33). Se crearon con estos comandos:

```sh
git tag -a v0.5.0 0692e6a -m "v0.5: interfaz recortada, bordes, estrategias por objeto, experimento y cabeza

R24 interfaz recortada · R25 bordes (PCF bilineal + alpha-to-coverage)
R26 una homografía por objeto · R27 respuestas.txt (⌘E, ⌘R)
R28 seguir la cabeza con la webcam · R29 la cabeza traslada, y en la pieza al revés
Desviaciones en docs/BITACORA.md (v0.5)."

git tag -a v0.6.0 -m "v0.6: oclusión y huecos

R30 oclusión original (profundidad de G0) · R31 ver y medir huecos
R32 capas por objeto (solo con oclusión original) · R33 cierre
Implementado sobre la malla G1; desviaciones en docs/BITACORA.md (v0.6)."
```

---

## Desviaciones

- **R4.5 compara solo el interior de la imagen.** Contando todos los píxeles
  válidos, la diferencia daba 2.44/255: pasaba, pero justo. El diagnóstico
  mostró que salía toda de 383 píxeles negros, todos en el borde de la
  imagen y ninguno junto al fondo. La malla va del centro del primer píxel
  al centro del último, así que la última fila y la última columna caen
  sobre su borde derecho e inferior, y la regla top-left no las pinta. Se
  excluye el anillo de un píxel del borde; el resultado es 0.00/255.
- **R6, aceptación: "con Por objeto hay menos paredes entre objetos que con
  Global" no se cumple en esta escena.** Se dejó la definición de R6.1 tal
  cual y se midió (tabla en la entrada de R6). Dos razones:
  1. Con R6.1, todo triángulo con IDs distintos es pared. El número de
     paredes entre objetos (473) es el mismo en las dos estrategias: no
     puede bajar.
  2. Si se miran solo los saltos de d' en esos bordes, "Por objeto" los
     hace **más grandes**, no más chicos (salto medio 2.90 contra 0.91 con
     s = 1). La global solo invierte el signo de las diferencias:
     `Δd' = −s·Δd`. "Por objeto" pone cada objeto en su propio pivote (piso
     3.75, esfera 4.25, cubo 5.83), y en la silueta de la esfera el piso de
     atrás termina mucho más cerca que el borde de la esfera.
  Queda para que Santiago decida: cambiar la definición de pared, cambiar
  la expectativa o usar la híbrida (R7) para estudiarlo. No se forzó el
  resultado.
  **Resuelto en R9.3:** la regla de IDs se quitó y la expectativa pasó a
  ser un resultado a registrar. Con la definición nueva sigue sin cumplirse
  (tabla en la entrada de R9): es un hallazgo sobre los bordes de oclusión.
- **R9.1, límite de 150 ms: se cumple en Release, no en Debug.** En Release
  recalcular la pieza tarda 11 ms (mediana) con N = 1024. En Debug (sin
  optimizar) tarda ~370 ms, y con N = 768 seguía en 220 ms: bajar a 768 no
  arreglaba Debug y sí empeoraba la imagen. Se quedó N = 1024 y el límite
  se evaluó en Release. En Debug el slider `s` responde con ~0.4 s de
  retraso; orbitar no se afecta (59 FPS en los dos).


### v0.3

- **R10.2: `Untitled.swift` no estaba vacío.** Tenía el encabezado de
  plantilla de Xcode (7 líneas de comentario, sin código). Se borró igual.
  Como ya estaba en el índice, entró sin querer en el primer commit de
  `feat/r10-orden` (el de los requisitos) y se borró en el commit
  siguiente; no se reescribió la historia para quitarlo.
- **R10: las notas de investigación** (`docs/Reverspectivas multiobjeto
  estrategias de inversión.md`) también estaban sin commit y el documento no
  decía qué hacer con ellas. Se commitearon: borrarlas perdía trabajo y
  dejarlas fuera no cumplía "`main` limpio".
- **§5, fragmentos de código en el PDF.** Con XeLaTeX, `listings` no maneja
  caracteres fuera de Latin-1 (θ, →, ·, −, ✓…): los imprime en otro orden
  ("2θ" sale "θ2") y hasta escribe los de las líneas que se salta, así que
  `\lstinputlisting` con `rangebeginprefix` no sirve tal cual. Las marcas en
  el código son las pedidas (`// lp> nombre` … `// lp< nombre`), pero las
  saca un script (`docs/literate/fragmentos.swift`, lo corre `compilar.sh`)
  que escapa esos caracteres para `listings`. La regla se mantiene: el
  código se cita del archivo real, nunca copiado a mano. De paso, cada
  listado muestra su archivo y sus líneas reales.
- **R13.5: sin segundo esquema de Xcode.** `.gitignore` deja fuera
  `xcshareddata/` (commit `e26fb3b`), así que un esquema compartido no
  llegaría al repo. Se documentó cómo pasar `--escena prueba` (en la entrada
  de R13, en el README y en el PDF).
- **R13: argumentos `--vista` y `--orbita`**, no pedidos. Sirven para tomar
  las capturas de R13.6 y R14.8 en la misma pose exacta; con gestos, la
  ventana recibía eventos del trackpad y θ no quedaba donde se pedía (lo
  mismo que pasó en R6).
- **R14.4: `zMax` = 15 m** (absoluto). El far plane del visor es 20; 15 deja
  5 m para alejar el visor detrás de C. Es más de lo que necesitan las
  escenas (pasillo: z' máx. 6.95; prueba: 14.51).
- **R14.7, "un punto en su pivote no se mueve" en la híbrida:** en la
  híbrida, un punto en el pivote de su objeto sí se mueve si ese pivote no es
  el global (lo mueve el término de orden). La prueba usa un objeto cuyo
  pivote es igual al global, el único punto fijo de la fórmula.
- **R14: P sigue usando el pivote en distancia** en los dos espacios, para
  que el centro de la órbita y θ no salten al cambiar de espacio.
- **R11.6: una cuarta textura** (Square Tiles 03, para el techo del
  pasillo), además de las tres pedidas.

---

### v0.4

- **R17.2–R17.3: posición homogénea en vez de `atributo/q`.** Pedía dividir
  por q en el vertex shader e interpolar `atributo/q` y `1/q`. Falla cuando un
  triángulo tiene vértices con q < 0 (más cerca que el plano de fuga): en G1
  pasa por el infinito y dividir lo rompe. Entregar `vistaProyeccion · H·X`
  sin dividir deja que la GPU recorte en homogéneas e interpole lineal en G0:
  hace sola la corrección y maneja el infinito. El interruptor "Corrección q"
  quedó como "dividir o no dividir".

- **R20.3: `z_min > D/2` en vez de `z_min > 0.6·D` como chequeo.** El 0.6
  de R13.3 era un margen de diseño para el pasillo. La condición dura es
  D/2 (con s = 1, lo que esté más cerca se va al infinito). El chequeo
  exige D/2 y muestra la razón; la escena de prueba de v0.2 queda en 0.58 y
  la esfera en 0.60.

- **R21.3: aviso de Swift Charts en la consola** (resuelto en R24). Al mostrar
  la curva del medidor, la consola imprime una vez: `Charts: Custom
  UnitPoint values are not supported in AxisValueLabel's anchor property.
  Please use leading, topLeading, center, etc.` El código no pone ningún
  `anchor`: el gráfico solo usa `AxisMarks(values:)`, `chartXAxisLabel` y
  `chartYAxisLabel` (`App/PanelControl.swift`), así que el aviso sale de
  dentro de Charts. No se probó qué modificador lo dispara. Es inofensivo:
  la curva se dibuja y no hay errores de validación de Metal. Revisando la
  curva a mano (19 nov) salieron dos detalles más, también sin arreglar: la
  etiqueta "30" del eje θ no aparece (se ven −30, −15, 0 y 15), y el θ_max
  del panel sale ±8° en el pasillo y no ±7° como en la consola, porque el
  barrido del panel va de 2° en 2° (`Renderer.swift`, `paso: 2`) y el de la
  consola de 1° en 1°.

### v0.5

- **R25.1: PCF bilineal sobre 2×2 en vez de 3×3.** El requisito pedía
  comparar con los 3×3 vecinos. Se probaron los dos y se dejó el bilineal
  2×2: el 3×3 plano dejaba el borde granulado y comía la superficie junto a
  lo que la tapa (la respuesta en el píxel vecino a un borde nunca llega a
  1, y con alpha-to-coverage eso es un halo). El bilineal coincide con la
  prueba de un píxel en el centro de cada píxel de la foto, así que desde C
  no cambia nada, y entre centros da una rampa de un píxel. Detalle en la
  entrada de R25.

- **R28: el seguidor se centra solo al encontrar la cara.** R28.3 pide que
  Centrar tome la posición actual como θ = 0; además, la primera cara de
  cada encendido se toma como cero. Sin eso, el visor saltaba al sesgo de
  la webcam (arriba de la pantalla) apenas se encendía. Centrar sigue
  disponible para recalibrar.
- **R28: la apertura de la webcam es un supuesto (65°).** macOS no la da
  (`AVCaptureDevice.Format.videoFieldOfView` no existe en macOS). Si es
  otra, θ queda escalado (ganancia distinta de 1), no con otro signo.
- **R28: la cabeza pisa la órbita del trackpad** mientras hay cara (el zoom
  sigue). Ignorar los gestos de órbita pedía tocar el Renderer, que estaba
  fuera de esta rama. Desde R29 un gesto quita la ventana y el próximo
  cuadro de la cabeza la vuelve a poner.
- **R29: la cabeza traslada en vez de orbitar, y en la pieza va al revés.**
  Cambia lo que pedía R28 (orbitar con ganancia +1), después de probarlo
  con la cámara. Detalle en la entrada de R29.

- **R27.2: ⌘R en vez de la barra espaciadora.** La barra espaciadora como
  atajo de un botón se come los espacios del campo de notas, y solo
  funcionaría con la ventana Experimento al frente. ⌘R está en el menú
  Experimento y funciona con cualquier ventana al frente (durante la prueba,
  al frente está el visor).

### v0.6

- **El documento de v0.6 se escribió sobre v0.3** (rejilla y `fs_pieza`).
  Se implementó sobre la malla G1 de v0.4/v0.5, que es la pieza de hoy. La
  tabla de correspondencias está al principio de
  `docs/reverspective-lab-requisitos-v0.6.md`.
- **R16 del documento (escena piso + cubo): no se creó otra escena.**
  `cubo` (v0.4) ya es un cubo sobre un piso, y la escena por defecto sigue
  siendo la del experimento.
- **R30: sin `dOriginal` por vértice ni `in.position.z`.** La malla trae su
  punto de G0 por fragmento; la oclusión física usa su propio pipeline sin
  escribir profundidad (más rápido e idéntico a v0.5), en vez de devolver
  `in.position.z`.
- **R31: el hueco no son paredes.** En la malla no hay paredes estiradas.
  Hueco es la geometría dentro de la foto de C que queda sin nada visible
  encima, pintada con una pasada de magenta debajo de la pieza.
- **R32: una capa es solo una foto de distancia.** Sin rejilla, color ni
  `Pieza` por capa: la malla ya tiene su color. Cada objeto se compara con
  su propia foto en el filtro de visibilidad.

## Cómo correr la demo

### v0.6 (oclusión y huecos)

1. Escena **Cubo de esquina**, vista **Pieza** (⌘2). Ir a C (⌘0): igual que
   la escena.
2. Orbitar unos 25° con Oclusión **Física**: el piso invertido corta el
   cubo.
3. **Original**: el cubo queda entero delante. θ, θ′ y la curva no cambian.
4. **Ver huecos**: el piso que el cubo le tapaba a C, en magenta; **Medir**
   da el %. Orbitar más y medir otra vez: crece.
5. **Capas por objeto**: el magenta se vuelve piso; Medir baja a ~0 %.
   Volver a Física apaga las capas.
6. Lo mismo en la esfera (la pared detrás) y en la calle (quedan en
   magenta las caras laterales de los edificios).

O directo: `--escena cubo --vista pieza --orbita 25 --oclusion original --huecos --capas`.

### v0.4 (G0 → G1)

1. Correr en Debug (⌘R). La consola muestra la autoprueba (**9/9**) y, unos
   segundos después, la línea del medidor (θ_max del pasillo: ±7°).
2. **Pieza (malla)** (⌘3) + **Ir a C** (⌘0): idéntica al pasillo. Mover `s` de
   −1 a 1: desde C no cambia nada.
3. Orbitar ±10° con `s = 1`: la pirámide, con las texturas originales.
   Bajar `s` hacia 0: la pieza se aplana hacia un cuadro.
4. **Modo debug:** con "Puntos de fuga físicos" se ve la punta de la
   pirámide como una cruz, con las aristas del pasillo prolongadas hasta
   ella. Encender "Planos del infinito y de fuga" y "Líneas de visión".
5. **Corrección q** apagada: la textura se tuerce dentro de cada triángulo.
   **Solo lo que ve C** apagado (en la calle): aparece lo escondido.
6. **Medidor de ilusión:** θ′ con signo contrario a θ ("te sigue"), el error
   en grados y θ_max. Mover el umbral.
7. Cambiar de escena en la barra de herramientas (cubo, calle, esfera,
   cara): lo mismo en cada geometría.
8. **Pieza (foto)** orbitada de lado: apagar "Mipmaps en la foto" y ver el
   moiré en las baldosas.

Para crear el tag después de la prueba a mano:

```sh
git tag -a v0.4.0 -m "v0.4: G0 -> G1

R16 homografía en el núcleo, R17 pieza como malla (posición homogénea,
visibilidad contra la foto, luz pintada), R18 modo debug, R19 mipmaps en la
foto, R20 cubo/calle/esfera/cara con texturas procedurales, R21 medidor de
ilusión, R22 cierre. Desviaciones: R17.2 posición homogénea en vez de
atributo/q; R20.3 chequeo z_min > D/2."
```


### v0.3 (el pasillo)

1. Abrir `ReverspectiveLab.xcodeproj` y correr en Debug (⌘R). Arranca el
   **pasillo texturizado**. Revisar que el panel diga **Autoprueba ✓ 7/7**.
   Las miniaturas muestran color, distancia e ID (todo el pasillo es un
   objeto: ID en un solo color). En Debug el slider `s` tarda en responder;
   para la clase, después de ver la autoprueba se puede correr en Release
   (Product → Scheme → Edit Scheme → Run → Build Configuration).
2. **Pieza invertida** + **Ir a C**: la pieza se ve idéntica al pasillo.
3. **Espacio: Distancia**, orbitar ±10° (θ en el panel): aparece la
   ilusión, pero las paredes se ven **curvas**.
4. **Espacio: 1/z**, orbitar ±10°: las caras son **planas**; es una pirámide
   truncada que sobresale, con el fondo del pasillo en la punta. El pasillo
   "sigue" al observador, como en los videos de Hughes.
5. El panel muestra θ, % de paredes y % de recortados (0.0 % y 0.0 % en el
   pasillo con s = 1, en los dos espacios).
6. Con el argumento `--escena prueba` (Edit Scheme → Run → Arguments) arranca
   la escena de v0.2, con baldosa en el piso; todo lo de abajo sigue igual.

### v0.2 (escena de prueba, `--escena prueba`)

1. Se ve la escena original con las tres fotos en miniatura: color,
   distancia en grises e ID en colores.
2. En **Vista**, elegir **Pieza invertida** y pulsar **Ir a C**. La pieza se
   ve idéntica a la escena, aunque su relieve está al revés.
3. Orbitar despacio unos ±10° (θ en el panel). La escena parece girar en
   sentido contrario: la esfera "convexa" es en realidad un cuenco y sigue
   al observador.
4. Orbitar más y activar **Resaltar paredes**. Aparecen en rojo los
   triángulos estirados donde se rompe la ilusión; el panel muestra θ y el
   % de paredes.
5. Mover el slider **s** (0 = plano, 1 = inversión completa) y cambiar la
   **estrategia** (Global / Por objeto / Híbrida) para ver cómo cambian las
   paredes. En esta escena Por objeto da **más** paredes que Global, por
   los bordes entre objetos (resultado registrado en R9). En **1/z** hay
   muchas menos paredes y ningún recortado (tabla en el PDF, capítulo R14).
