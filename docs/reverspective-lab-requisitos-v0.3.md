# ReverspectiveLab — Requisitos del release v0.3 ("efecto base Hughes")

> Documento para que Claude Code implemente. Léelo completo antes de empezar.
> Autor del proyecto: Santiago (curso Computación Visual Interactiva, Uniandes).
> Las convenciones permanentes están en `CLAUDE.md` y las del release anterior
> en los requisitos v0.2 (secciones 3 y 8 siguen vigentes). Este documento
> define **qué** construir en v0.3 y **cómo saber que quedó bien**.

---

## 0. Contexto

**Por qué este release.** Después de v0.2, el profesor sugirió como siguiente
paso "ponerle texturas y simular el caso de los videos": las reverspectivas
clásicas de Patrick Hughes, donde un pasillo o una calle pintados con
perspectiva se convierten en una pirámide que sobresale hacia el observador.

**No es otro proyecto.** Es otra escena de entrada para el mismo pipeline
(fotos → rejilla → pieza → visor → θ/paredes). Si la escena es un pasillo que
se aleja, al invertirlo sale la pirámide, con el fondo del pasillo en la punta.

**Lo nuevo en v0.3:**
1. Texturas con líneas de fuga en la escena. La pieza ya hereda el color de la foto, así que hereda la textura sin trabajo extra.
2. Separar **objeto** (grupo que se invierte junto) de **material** (textura de cada cara).
3. Una escena de pasillo cerrada al fondo.
4. Un segundo espacio de inversión, **por 1/z**, que conserva los planos. La inversión actual por distancia radial dobla las paredes planas.
5. Un documento PDF en estilo *literate programming*, en español, para que Santiago se ponga al día con todo lo que se escribió.

**Quién escribe.** Esta semana Santiago no tiene tiempo: Claude Code escribe
todo el código y el documento. Por eso el PDF (§5) es un entregable de primera
clase, no un extra.

**Fuera de alcance:** el inspector de objetos, cambiar de escena en vivo
(reconstruir la pieza en caliente), meter objetos dentro del pasillo, compute
shaders, push.

---

## 1. Demo esperada (prueba de aceptación final)

1. Abre la app. La escena por defecto es el **pasillo texturizado** (piso de baldosa, paredes de ladrillo, fondo con ventanas o similar). Las miniaturas muestran color, distancia e ID.
2. "Pieza invertida" + "Ir a C": la pieza se ve **idéntica** al pasillo, texturizada.
3. Espacio **distancia**, orbitando ±10°: la ilusión aparece, pero las paredes de la pieza se ven **curvas**.
4. Espacio **1/z**, orbitando ±10°: las caras son **planas**; se ve una pirámide truncada que sobresale, con el fondo del pasillo en la punta. La ilusión de "pasillo que sigue al observador" es la de los videos de Hughes.
5. El panel muestra θ, % de paredes y % de recortados (≈ 0 % en el pasillo con s = 1).
6. Con el argumento `--escena prueba` la app arranca con la escena de v0.2 (esfera, cubo, piso), ahora con textura en el piso, y todo sigue funcionando.

---

## 2. Reglas de trabajo para Claude Code

1. **Ramas:** una por hito, desde `main` actualizado: `feat/r10-orden`, `feat/r11-texturas`, `feat/r12-objeto-material`, `feat/r13-pasillo`, `feat/r14-inversion-1z`, `feat/r15-documento`. Al cumplir los criterios del hito: `git merge --no-ff` a `main` y se borra la rama. Nunca commits directos en `main`.
2. **Commits atómicos con coautoría.** Un commit por cambio lógico; cada uno compila y la app corre. Mensajes en inglés, imperativo ("Add …", "Move …"). **Todos** los commits llevan al final el trailer:
   ```
   Co-Authored-By: Claude <noreply@anthropic.com>
   ```
   No cambies `git config` (autor y correo siguen siendo los de Santiago).
3. **Incremental:** cada hito termina en algo que se ve o se prueba. Si el tiempo se acaba en R13, lo integrado hasta ahí sigue siendo mostrable.
4. **Verificación en cada hito**, cada comando por separado y cortando en el primer fallo:
   - `xcodebuild -project ReverspectiveLab.xcodeproj -scheme ReverspectiveLab -destination 'platform=macOS' build`
   - `swift test`
   - Correr en Debug: autopruebas en ✓ y sin errores de Metal API/GPU Validation.
5. **Sin dependencias externas en la app** (solo Swift, SwiftUI, Metal, MetalKit, ModelIO, simd). Para el PDF se usa XeLaTeX (§5).
6. **Código didáctico:** nombres del dominio en español, doc comments (`///`) que expliquen el porqué, nada de abstracciones "por si acaso".
7. **Si algo de este documento resulta incorrecto**, no lo fuerces: mide, corrige, deja el porqué en el commit y anótalo en "Desviaciones" (bitácora y PDF).
8. **No hagas push ni crees el tag.** Deja escrito el comando del tag (§6).

---

## 3. Convenciones nuevas

Se suman a la sección 3 de v0.2.

| Concepto | Definición |
|---|---|
| **Objeto** | Grupo de superficies que se invierte junto. Es lo que usan los pivotes por objeto, la estrategia híbrida y el chequeo de "IDs". Lo guarda la foto de ID (`r16Uint`) |
| **Material** | Textura y repetición (`uvEscala`) de una cara. No entra en la inversión |
| **z(i, j)** | Profundidad a lo largo del eje de C: `z = d · dot(r(i,j), adelante_C)`. Positiva delante de C |
| **w** | `1/z`. Variable en la que trabaja el espacio de inversión 1/z |
| **Espacio de inversión** | `distancia` (el de v0.2, sobre `d`) o `inversoProfundidad` (sobre `w`) |

---

## 4. Hitos

### R10 — Ordenar lo pendiente · **Must**

- R10.1 Hay trabajo sin commit en `main` (pan con Shift, `MapaAtajos`). Muévelo a `feat/r10-orden` sin perderlo (`git stash` / `git switch -c`), commitéalo en commits atómicos e intégralo.
- R10.2 Borra `Untitled.swift` (vacío, en staging).
- R10.3 `EscenaPrueba.swift` tiene el piso comentado, y eso rompe el chequeo "fila N−1 con ID del piso". Revisa `git log`/`git diff` para ver si se comentó a propósito. Si no hay una razón escrita, reactívalo. Si la hay, ajusta el chequeo y anótalo en "Desviaciones".
- R10.4 Verifica que `xelatex` existe (`which xelatex`). Si no está, **no instales MacTeX**: sigue con el código y deja un aviso destacado al inicio de la bitácora para que Santiago lo instale antes de R15.

Aceptación: `main` limpio (`git status` sin cambios), compila y la autoprueba está en ✓.

---

### R11 — Texturas en la escena · **Must**

**Objetivo:** los objetos de la escena pueden llevar textura, y la foto de color sale texturizada.

- R11.1 `VertexLayout`: agrega `attribute(2)` = UV (`float2`). ModelIO ya genera UVs en planos y cajas; verifica offsets y stride reales con `MemoryLayout` y no los supongas.
- R11.2 `Uniforms` (Swift y Metal **en el mismo commit**, revisando `MemoryLayout<Uniforms>.stride`): agrega `uvEscala: float2` y `usaTextura: uint`. `VertexIn`/`VertexOut` llevan la UV.
- R11.3 `sombrear(...)` recibe `texture2d<float>` + sampler. El color base sale de la textura si `usaTextura`, y si no de `baseColor`. Lo usan `fs_main` y `fs_fotos`, para que la foto de color salga texturizada.
- R11.4 Sampler: `repeat`, filtro lineal, mipmaps lineales, anisotropía 8. Sin mipmaps, un pasillo visto en ángulo rasante hace moiré.
- R11.5 Nuevo `Scene/Texturas.swift`: carga con `MTKTextureLoader` desde el bundle, con `.generateMipmaps: true` y `.SRGB: false`. El pipeline trabaja en espacio gamma; cargar como sRGB rompería el balance de color. Documenta esta decisión en el código, la bitácora y el PDF.
- R11.6 Texturas de **Poly Haven (CC0)**, 1K, solo el mapa diffuse, en `ReverspectiveLab/Recursos/Texturas/`. Al menos: baldosa para piso, ladrillo para paredes y una con ventanas, puertas o estanterías para el fondo (algo con líneas rectas marcadas). Créditos en el README con nombre del asset, autor y enlace. Que solo las texturas entren al bundle (ver R9.4 de v0.2: ni `docs/` ni el README).
- R11.7 Unifica el loop de dibujo duplicado (`Renderer` y `PasadaFotos`; deuda de v0.2 §6), porque ahora los dos tienen que enlazar la textura: extrae `dibujarObjetos(encoder:viewProjection:)` y que lo usen los dos.
- R11.8 En `EscenaPrueba`, ponle textura de baldosa al piso.

Aceptación: la escena de prueba muestra el piso texturizado, sin moiré visible al orbitar; la miniatura "Color" lo muestra; desde C la pieza se ve igual (autoprueba R4.5 en ✓).

---

### R12 — Separar objeto y material · **Must**

**Por qué.** Hoy un ID es a la vez "objeto" y "superficie". En el pasillo, si cada pared tuviera su ID, la estrategia por objeto invertiría cada pared alrededor de su propia mediana: las paredes se despegarían en las esquinas y aparecerían paredes falsas donde no hay salto real. Para Hughes, el pasillo entero es **un** objeto con varios materiales.

- R12.1 `ObjetoEscena` tiene un ID de objeto (va a la foto de ID) y su propio material (textura + `uvEscala`). Varias mallas pueden compartir ID de objeto con materiales distintos.
- R12.2 La foto de ID sigue guardando solo el ID de objeto. Las miniaturas y los pivotes no cambian de lógica.
- R12.3 La escena de prueba queda igual (cada objeto con una sola malla); por eso este hito **no debe cambiar nada visible** ni ningún número de la autoprueba.

Aceptación: `swift test` y autopruebas idénticas a R11.

---

### R13 — Escena pasillo y catálogo · **Must**

- R13.1 Nuevo `Scene/CatalogoEscenas.swift`: `enum CatalogoEscenas: CaseIterable { case prueba, pasillo }`, con `crear(device:)` y `chequeosEsperados`. Es una tabla: una escena nueva es un caso más, no un `if`.
- R13.2 Nuevo `Scene/EscenaPasillo.swift`: cinco planos (piso, techo, pared izquierda, pared derecha y fondo) que forman **un solo objeto** (ID 1) con cinco materiales. Normales hacia adentro. `uvEscala` según el largo de cada cara, para que los ladrillos tengan tamaño parecido en todas.
- R13.3 **Restricción de diseño (importante):** en el espacio 1/z con global y s = 1, todo punto con `z < D/2` se manda al infinito o detrás de C (ver R14). Por eso **la parte visible más cercana del pasillo tiene que estar más lejos que D/2**, con margen. Elige las medidas (largo, ancho, alto y distancia de C a la boca) para que:
  - la boca del pasillo llene la foto (sin fondo vacío, ID 0 ≈ 0 %),
  - `z_min visible > 0.6 · D` (D = mediana de z de los válidos),
  - el fondo quede dentro del far plane de C.

  Documenta las medidas y los valores medidos de `z_min`, `D` y la distancia al fondo en el encabezado del archivo, como en `EscenaPrueba`.
- R13.4 `Autoprueba.revisarFotos` deja de tener fijos los valores de `EscenaPrueba` y lee `chequeosEsperados` de la escena activa. En el pasillo: el píxel (N/2, N/2) cae en el fondo, a la distancia conocida (±0.01); la fila N−1 es piso (ID del pasillo); no hay píxeles de fondo vacío. Los chequeos de pieza desde C (R4.5) no cambian.
- R13.5 Elección de escena al arrancar: por defecto `pasillo`; con el argumento de lanzamiento `--escena prueba` (leído de `ProcessInfo.processInfo.arguments`), la de v0.2. Agrega un segundo esquema o documenta cómo pasar el argumento en Xcode. Cambiar de escena en vivo queda fuera de alcance.
- R13.6 Toma dos capturas (⌘⇧4 basta): pasillo desde C y pieza orbitada en espacio distancia, para el README y el PDF. Guárdalas en `docs/img/`.

Aceptación: pasos 1 a 3 de la demo. Autoprueba en ✓ en las dos escenas.

---

### R14 — Inversión por 1/z · **Must**

**Por qué conserva los planos.** En un plano que no pasa por C, `1/z` es una función lineal de las coordenadas del píxel (dividir la ecuación del plano por z). La fórmula nueva es lineal en `1/z`, así que la cara invertida sigue siendo plana. La inversión por distancia no lo es, y por eso dobla las paredes.

- R14.1 En `Core/Inversion.swift`: `enum EspacioInversion { case distancia, inversoProfundidad }` dentro de `ParametrosInversion`. Por defecto, `distancia` (comportamiento de v0.2 intacto).
- R14.2 La misma fórmula general de R7, aplicada sobre `w = 1/z`:

  `w' = [W + (W − w_b)·s_orden] + (w_b − w)·s_relieve`

  con `W = 1/mediana(z)` global y `w_b = 1/mediana(z del objeto)`. Luego `z' = 1/w'` y `d' = z' / dot(r, adelante_C)`. El vértice se sigue moviendo por su rayo, así que desde C la pieza se ve igual.

  Comprobación: con global y s = 1, `1/z' = 2/D − 1/z`. Un punto infinitamente lejano termina en `z' = D/2`, la punta de la pirámide.
- R14.3 Pivotes en z: agrega las medianas de z (global y por objeto) reutilizando `Core/Mediana.swift`.
- R14.4 **Recorte (dirección correcta).** Lo peligroso aquí son los puntos **cercanos** de la escena: si `w ≥ (1+s)·W/s`, entonces `w' ≤ 0` y el punto se va al infinito o detrás de C. Lo lejano es seguro: el infinito cae en un `z'` finito. Implementa:
  - `w' ≥ wMin`, con `wMin = 1/zMax` y `zMax` dentro del far plane del visor (elige y documenta el valor),
  - `z' ≥ 0.05 · D`, por simetría con el recorte de v0.2,
  - todo píxel afectado se cuenta como recortado.
- R14.5 `GeometriaPieza.calcular` recibe la dirección `adelante` de C (o la obtiene de `Camara`). `Paredes.calcular` no cambia: el umbral τ sobre el salto relativo de `d'` sirve en los dos espacios.
- R14.6 Panel, sección Inversión: un `Picker` "Espacio: Distancia / 1/z". Cambiarlo marca la pieza como sucia, igual que `s`.
- R14.7 Pruebas nuevas en `Tests/ReverspectiveCoreTests/`:
  - **Coplanaridad 1/z:** cuatro píxeles de un plano inclinado (no perpendicular al eje de C), invertidos en 1/z con global y s = 1, dan cuatro puntos coplanares (triple producto normalizado < 1e-4).
  - **Distancia dobla:** la misma prueba en espacio distancia da un triple producto normalizado **mayor** que un umbral claro. Se escribe como afirmación positiva ("no son coplanares"), así que la prueba pasa.
  - **Infinito → D/2:** con global y s = 1, `z = 1e6` da `z' ≈ D/2`.
  - **s = 0:** todo queda en `z' = D` (global) o en `z' = mediana z del objeto` (por objeto).
  - **Pivotes:** un punto en su pivote no se mueve, en las tres estrategias.
  - **Casos especiales:** la fórmula general con `s_orden = s_relieve` y `s_orden = −1` reproduce las versiones global y por objeto en 1/z.
  - **Recorte:** un punto con `z < D/2` (s = 1) queda recortado y con `w' ≥ wMin`.
- R14.8 Captura de la pieza orbitada en espacio 1/z, misma pose que la de R13.6, en `docs/img/`.

Aceptación: pasos 4 y 5 de la demo; % de recortados en el pasillo ≈ 0 con s = 1 en los dos espacios; `swift test` en verde.

---

### R15 — Documento literate programming + cierre · **Must**

Ver §5 para el contenido. Además:

- R15.1 `docs/BITACORA.md`: una entrada corta por hito (R10–R14) que diga qué se hizo y en qué capítulo del PDF está explicado. "Desviaciones" al día.
- R15.2 README: la escena del pasillo, las capturas de R13.6/R14.8, cómo elegir la escena y créditos de las texturas.
- R15.3 Verificación final limpia: `xcodebuild clean build`, `swift test`, autopruebas en las dos escenas y la demo §1 completa sin errores de validación.

---

## 5. El documento PDF (literate programming)

**Para quién.** Santiago: sabe programar (Kotlin, Java, TypeScript, Spring Boot), tiene buena base de álgebra lineal, pero lleva pocas semanas con Swift y Metal. Va a leer este documento **en lugar de** leer el diff, y después va a seguir programando él solo sobre este código. Si el documento da algo por sabido, no le sirve.

**Formato.**
- Fuente en `docs/literate/reverspective-v0.3.tex`, compilado con **XeLaTeX**. Script `docs/literate/compilar.sh` que lo compila (dos pasadas). El PDF generado **no** se commitea (`.gitignore`); el `.tex`, el script y las imágenes sí.
- Español, lenguaje sencillo. Cada término técnico nuevo se explica la primera vez que aparece, en 2–4 líneas. Si ayuda, con analogías a lo que Santiago ya conoce (por ejemplo, Spring Boot).
- **El código se cita desde los archivos fuente reales, no se copia a mano**, para que el documento no se desactualice. Usa `\lstinputlisting` con marcadores de rango en el código, como comentarios normales (por ejemplo `// lp> nombre` … `// lp< nombre`, con `rangebeginprefix`/`rangeendprefix` e `includerangemarker=false`). Define estilos de `listings` para Swift y Metal. Si los marcadores no funcionan bien con `listings`, usa otro método que cumpla la misma regla y anótalo en "Desviaciones".
- Escribe cada capítulo **en la misma rama del hito que explica** (el `.tex` crece con cada hito, mientras el contexto está fresco). En R15 se pule, se compila y se revisa de punta a punta.

**Estructura.**
1. **Cómo leer este documento.** Una ruta corta ("si tienes 30 minutos, lee los capítulos X e Y") y una ruta completa.
2. **El pipeline en una página.** Fotos → rejilla → pieza → visor, con un diagrama (TikZ o una imagen hecha con script), y qué cambió en v0.3.
3. **Un capítulo por hito (R11–R14).** Cada uno con:
   - la idea en palabras simples, antes de cualquier código;
   - el código citado en orden de lectura (no en orden de archivo), con el **porqué** de cada bloque y, en los bloques nuevos de Metal o Swift, qué hace cada línea;
   - un recuadro "Conceptos nuevos" (por ejemplo: UV, sampler, mipmap y anisotropía, `MTKTextureLoader`, la regla de que `Uniforms` debe coincidir byte a byte, `CaseIterable`, argumentos de lanzamiento);
   - "Cómo comprobarlo": qué prueba o autoprueba lo verifica y qué mirar en la app.
4. **Capítulo de matemática (R14), con más cuidado que el resto:**
   - por qué la inversión por distancia dobla un plano (con un ejemplo numérico pequeño);
   - por qué 1/z lo conserva (el argumento de la ecuación del plano dividida por z, paso a paso);
   - por qué el infinito termina en D/2 y por qué lo peligroso es lo **cercano**, no lo lejano;
   - de dónde sale la restricción `z_min > D/2` del diseño del pasillo;
   - la relación entre las tres estrategias y los dos espacios.
5. **Decisiones y desviaciones.** Cada decisión no obvia (sRGB apagado, objeto vs. material, medidas del pasillo, `zMax`) con su razón.
6. **Pendientes para Santiago.** Al menos:
   - Revisar si Ito et al. (2013) ya invierten en 1/z antes de presentarlo como aporte propio.
   - Probar la demo a mano y correr el comando del tag.
   - Qué falta para volver al plan: meter objetos dentro del pasillo y comparar estrategias.
7. **Glosario** de todos los términos nuevos, con la página donde se explican.

**Extensión:** la necesaria para que se entienda, sin relleno. Prioriza el capítulo de matemática y el de texturas.

---

## 6. Definición de terminado

- [ ] R10–R15 integrados a `main` con `--no-ff`, ramas borradas.
- [ ] Todos los commits con el trailer `Co-Authored-By: Claude <noreply@anthropic.com>`.
- [ ] `xcodebuild clean build` y `swift test` en verde en el último commit.
- [ ] Autopruebas en ✓ en las dos escenas; demo §1 sin errores de validación de Metal.
- [ ] `docs/literate/compilar.sh` genera el PDF sin errores (o, si no hay XeLaTeX, el aviso de R10.4 está en la bitácora y el `.tex` está completo).
- [ ] Bitácora, README y créditos de texturas al día.
- [ ] En la bitácora, el comando exacto para que Santiago cree el tag después de su prueba a mano:
      `git tag -a v0.3.0 -m "…"` (con el mensaje listando hitos y desviaciones).
- [ ] Sin push.

## 7. Trampas conocidas

| Trampa | Síntoma | Qué hacer |
|---|---|---|
| `Uniforms` distinto entre Swift y Metal | Basura o colores raros | Cambiar los dos lados en el mismo commit; revisar `MemoryLayout.stride` |
| UV que no llega o llega corrida | Textura estirada o de un solo color | Revisar offsets reales del layout de ModelIO, no suponerlos |
| Textura sin mipmaps | Moiré en el piso del pasillo | `.generateMipmaps: true` y `mipFilter = .linear` |
| Cargar JPG como sRGB | Colores lavados u oscuros respecto a v0.2 | `.SRGB: false` (decisión documentada) |
| Cada pared con su ID | Paredes falsas en las esquinas con "Por objeto" | Un objeto, varios materiales (R12) |
| Pasillo empieza muy cerca de C | Recorte masivo en 1/z | `z_min > 0.6·D` (R13.3) |
| Confundir `d` con `z` | Pieza deformada desde C | `z = d · dot(r, adelante_C)`; el vértice siempre se mueve por su rayo |
| Recorte del lado equivocado | Vértices en el infinito | Lo peligroso es lo cercano (R14.4) |
| Texturas o docs en el bundle equivocado | App pesada o docs dentro del .app | Solo `Recursos/Texturas` entra al bundle |
