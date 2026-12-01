//
//  Shaders.metal
//  ReverspectiveLab
//
//  Created by Santi T on 25/10/26.
//

#include <metal_stdlib>
using namespace metal;

// lp> vertex-in
/// Un vértice de la escena, armado por Metal según `VertexLayout.metal`.
/// El número de `[[attribute(n)]]` es el índice del atributo en ese
/// descriptor; así Metal sabe de qué offset del buffer sale cada campo.
struct VertexIn {
    float3 position [[attribute(0)]];
    float3 normal [[attribute(1)]];
    float2 uv [[attribute(2)]];     // coordenada de textura, de 0 a 1 en cada cara
};
// lp< vertex-in

// lp> uniforms-metal
/// Uniforms por objeto (buffer 1). `Escena.dibujarObjetos` los sube una vez
/// por objeto, así que son los mismos para todos los vértices y fragmentos
/// de un objeto dentro de un mismo draw call.
///
/// El mismo struct existe en Swift (Renderer.swift) y tiene que medir lo
/// mismo, campo por campo. `float2` se alinea a 8 bytes: `uvEscala` cae en
/// el byte 152, justo después de `objetoID`, sin hueco.
struct Uniforms {
    float4x4 modelMatrix;   // world space — usado para posición/normal en vs_main
    float4x4 mvpMatrix;     // clip space — el único que necesita out.position
    float4 baseColor;       // color base cuando no hay textura
    float shininess;        // usado solo en sombrear
    uint objetoID;          // usado solo en fs_fotos; 32 bits como el UInt32 de Swift
    float2 uvEscala;        // repeticiones de la textura en la cara
    uint usaTextura;        // 1 = color base de la textura; 0 = de baseColor
};
// Si alguien cambia un lado y no el otro, esto no compila.
static_assert(sizeof(Uniforms) == 176, "Uniforms tiene que medir lo mismo que en Swift");
// lp< uniforms-metal

/// Uniforms de la escena (buffer 2, distinto del buffer 1 de `Uniforms`).
/// Se suben una sola vez por frame en draw(), no por objeto — luz y
/// cámara no cambian de un objeto a otro.
struct SceneUniforms {
    float3 lightPosition;
    float3 cameraPosition;
};

/// Lo que produce vs_main y consume el fragment shader. `[[position]]` es
/// el único campo obligatorio — es lo que la GPU usa para rasterizar. Los
/// otros dos (worldPosition, worldNormal) viajan "de contrabando": el
/// rasterizador los interpola automáticamente entre los 3 vértices del
/// triángulo, sin que tengas que pedirlo explícitamente.
struct VertexOut {
    float4 position [[position]];
    float3 worldPosition;
    float3 worldNormal;
    float2 uv;          // también se interpola: cada píxel lee su punto de la textura
};

/// Vertex shader — una invocación por vértice, en paralelo.
///
/// Hace dos cosas: (1) transforma la posición a clip space para que el
/// rasterizador sepa dónde cae en pantalla, y (2) transforma posición y
/// normal a world space, que es donde el fragment shader hace la
/// iluminación (Blinn-Phong necesita posición/normal en el mismo espacio
/// que la luz y la cámara).
///
/// - Parameters:
///   - in: El vértice que le toca a esta invocación (posición y normal),
///     ya armado por Metal a partir del vertex buffer (buffer 0) usando el
///     descriptor de vértices del pipeline — `[[stage_in]]`.
///   - uniforms: Datos del objeto actual (buffer 1) — mismos para
///     todas las invocaciones de este draw call.
vertex VertexOut vs_main(VertexIn in [[stage_in]],
                          constant Uniforms &uniforms [[buffer(1)]]) {
    VertexOut out;
    float4 worldPos = uniforms.modelMatrix * float4(in.position, 1.0);
    out.position = uniforms.mvpMatrix * float4(in.position, 1.0);
    out.worldPosition = worldPos.xyz;
    // Sin escalado no-uniforme en la escena, la 3x3 superior de modelMatrix
    // transforma normales correctamente sin necesitar la inversa-transpuesta.
    out.worldNormal = (uniforms.modelMatrix * float4(in.normal, 0.0)).xyz;
    out.uv = in.uv;
    return out;
}

// lp> muestreo-escena
/// Cómo se leen las texturas de la escena.
///
/// - `address::repeat`: fuera de [0, 1] la textura se repite; con
///   `uvEscala` = 4 caben 4 baldosas a lo largo de la cara.
/// - `filter::linear`: mezcla los 4 texels más cercanos, sin escalones.
/// - `mip_filter::linear`: lejos, lee de una versión reducida (mipmap) de
///   la textura y mezcla entre los dos niveles más cercanos. Sin esto, un
///   piso visto en ángulo rasante hace moiré: cada píxel cubre muchas
///   baldosas y se lee solo una, casi al azar.
/// - `max_anisotropy(8)`: en ángulo rasante el píxel cubre un trozo largo y
///   angosto de la textura; hasta 8 lecturas a lo largo de ese trozo evitan
///   que el piso se vea borroso a lo lejos.
///
/// `constexpr` lo crea el compilador del shader: no hace falta un
/// `MTLSamplerState` en Swift.
constexpr sampler muestreoEscena(address::repeat, filter::linear,
                                 mip_filter::linear, max_anisotropy(8));
// lp< muestreo-escena

/// Blinn-Phong: ambient + diffuse (N·L) + specular (N·H, término de Blinn).
///
/// Función normal (sin `fragment`) para que la compartan `fs_main` y
/// `fs_fotos`: la foto de color tiene que verse igual que la pantalla.
///
/// `in` no es el dato de ningún vértice: es el resultado de interpolar
/// `worldPosition`/`worldNormal` de los 3 vértices del triángulo según
/// qué tan cerca esté este píxel de cada uno (coordenadas baricéntricas,
/// slide 4) — por eso dos píxeles vecinos del mismo triángulo tienen
/// normales ligeramente distintas, y de ahí sale el sombreado suave.
///
/// - Parameters:
///   - in: Posición y normal en world space, ya interpoladas por el
///     rasterizador — específicas de este píxel, no de un vértice.
///   - uniforms: Color base y shininess del objeto (buffer 1).
///   - scene: Posición de luz y cámara (buffer 2), iguales para
///     todos los píxeles del frame.
///   - textura: el color base de la cara, si `uniforms.usaTextura`.
///   - muestreo: cómo leer la textura (ver `muestreoEscena`).
/// - Returns: Color RGB del píxel, sin alfa.
// lp> sombrear
float3 sombrear(VertexOut in, constant Uniforms &uniforms, constant SceneUniforms &scene,
                texture2d<float> textura, sampler muestreo) {
    // El color base: de la textura (repetida `uvEscala` veces) o fijo.
    float3 base = uniforms.usaTextura != 0
        ? textura.sample(muestreo, in.uv * uniforms.uvEscala).rgb
        : uniforms.baseColor.rgb;

    float3 N = normalize(in.worldNormal);
    float3 L = normalize(scene.lightPosition - in.worldPosition);
    float3 V = normalize(scene.cameraPosition - in.worldPosition);
    float3 H = normalize(L + V);

    float ambient = 0.12;
    float diffuse = max(dot(N, L), 0.0);
    float specular = pow(max(dot(N, H), 0.0), uniforms.shininess);

    return base * (ambient + diffuse) + specular * 0.6;
}
// lp< sombrear

/// Fragment shader de la pantalla — una invocación por píxel cubierto.
// lp> fs-main
fragment float4 fs_main(VertexOut in [[stage_in]],
                         constant Uniforms &uniforms [[buffer(1)]],
                         constant SceneUniforms &scene [[buffer(2)]],
                         texture2d<float> textura [[texture(0)]]) {
    return float4(sombrear(in, uniforms, scene, textura, muestreoEscena), uniforms.baseColor.a);
}
// lp< fs-main

/// Lo que escribe `fs_fotos`: un valor por cada imagen de la pasada.
/// `[[color(n)]]` manda el campo a `colorAttachments[n]` en Swift, y el tipo
/// tiene que corresponder al formato de esa textura.
struct FotosDesdeC {
    float4 color     [[color(0)]];   // fotos.color      rgba8Unorm
    float  distancia [[color(1)]];   // fotos.distancia  r32Float
    ushort id        [[color(2)]];   // fotos.id         r16Uint
};

/// Fragment shader de las fotos de la cámara C: color, distancia e ID en
/// una sola pasada.
///
/// La distancia es radial: `length(punto − C)`, a lo largo del rayo que sale
/// de C y pasa por este píxel. No sirve el z-buffer, porque guarda un valor
/// deformado por la perspectiva y medido a lo largo del eje de la cámara.
/// Para eso `scene.cameraPosition` tiene que ser la posición de C, no la
/// del visor.
// lp> fs-fotos
fragment FotosDesdeC fs_fotos(VertexOut in [[stage_in]],
                              constant Uniforms &uniforms [[buffer(1)]],
                              constant SceneUniforms &scene [[buffer(2)]],
                              texture2d<float> textura [[texture(0)]]) {
    FotosDesdeC out;
    // La misma función que la pantalla: la foto de color sale texturizada.
    out.color = float4(sombrear(in, uniforms, scene, textura, muestreoEscena), 1.0);
    out.distancia = distance(in.worldPosition, scene.cameraPosition);
    out.id = ushort(uniforms.objetoID);
    return out;
}
// lp< fs-fotos

// MARK: - Miniaturas de las fotos

/// Qué se le pasa a `fs_miniatura` para cada foto (buffer 0 del fragment).
/// El mismo struct existe en Swift (`MiniaturaUniforms` en Miniaturas.swift):
/// si se cambia uno, se cambia el otro en el mismo commit.
struct MiniaturaUniforms {
    uint  tipo;     // 0 = color, 1 = distancia, 2 = ID
    float dMin;     // distancia mínima entre los píxeles válidos
    float dMax;     // distancia máxima entre los píxeles válidos
};

struct MiniaturaOut {
    float4 position [[position]];
    float2 uv;
};

/// Un cuadrado que llena todo el viewport, sin vertex buffer: con
/// `drawPrimitives(.triangle, vertexCount: 6)` Metal llama a esta función 6
/// veces, y `[[vertex_id]]` dice cuál de los 6 vértices toca. El tamaño y la
/// posición en pantalla los decide `setViewport` en Swift.
vertex MiniaturaOut vs_miniatura(uint vid [[vertex_id]]) {
    // Dos triángulos en NDC: (−1, −1) es la esquina inferior izquierda.
    const float2 esquinas[6] = { {-1, -1}, {1, -1}, {-1, 1},
                                 {-1,  1}, {1, -1}, { 1, 1} };
    float2 p = esquinas[vid];

    MiniaturaOut out;
    out.position = float4(p, 0.0, 1.0);
    // En NDC y crece hacia arriba; en las texturas la fila 0 está arriba.
    // Por eso v = (1 − y)/2: el borde de arriba del cuadrado lee la fila 0.
    out.uv = float2((p.x + 1.0) * 0.5, (1.0 - p.y) * 0.5);
    return out;
}

/// Colores falsos fijos por ID: 0 (fondo) negro y luego colores bien
/// distintos entre sí. Del 4 en adelante se repiten.
float3 colorDeID(ushort id) {
    if (id == 0) { return float3(0.0); }
    const float3 paleta[4] = { {0.95, 0.30, 0.25},    // 1 esfera: rojo
                               {0.25, 0.80, 0.35},    // 2 cubo: verde
                               {0.25, 0.45, 0.95},    // 3 piso: azul
                               {0.95, 0.85, 0.20} };  // 4: amarillo
    return paleta[(id - 1) % 4];
}

/// Pinta una de las tres fotos según `u.tipo`.
///
/// La foto de ID es `r16Uint`, una textura de enteros: se declara como
/// `texture2d<ushort>` y se lee con `read(uint2)` en coordenadas de píxel.
/// `sample()` no sirve con texturas enteras, porque mezclar (filtrar) IDs
/// no tiene sentido: el promedio entre la esfera (1) y el piso (3) no es el
/// cubo (2). La distancia también se lee con `read`, para ver los valores
/// tal cual, sin mezclar.
fragment float4 fs_miniatura(MiniaturaOut in [[stage_in]],
                             constant MiniaturaUniforms &u [[buffer(0)]],
                             texture2d<float>  color     [[texture(0)]],
                             texture2d<float>  distancia [[texture(1)]],
                             texture2d<ushort> id        [[texture(2)]]) {
    if (u.tipo == 0) {
        constexpr sampler lineal(filter::linear);
        return float4(color.sample(lineal, in.uv).rgb, 1.0);
    }

    // De UV (0…1) a píxel (0…N−1). El min evita salirse en uv = 1.
    uint2 tam = uint2(id.get_width(), id.get_height());
    uint2 pixel = min(uint2(in.uv * float2(tam)), tam - 1);
    ushort objeto = id.read(pixel).r;

    if (u.tipo == 1) {
        if (objeto == 0) { return float4(0.0, 0.0, 0.0, 1.0); }   // fondo: el ID manda
        float d = distancia.read(pixel).r;
        float t = saturate((d - u.dMin) / (u.dMax - u.dMin));    // 0 = cerca, 1 = lejos
        // Cerca claro, lejos oscuro. El gris no baja de 0.15 para que lo más
        // lejano no se confunda con el fondo negro.
        float gris = mix(1.0, 0.15, t);
        return float4(float3(gris), 1.0);
    }

    return float4(colorDeID(objeto), 1.0);
}

// MARK: - Pieza invertida

/// Un vértice de la pieza. Llega de dos buffers distintos (ver
/// `Pieza.descriptorVertices` en Swift): la posición cambia con la
/// inversión, la UV y la marca de válido no.
struct PiezaIn {
    float3 posicion [[attribute(0)]];   // buffer 0: dinámico
    float2 uv       [[attribute(1)]];   // buffer 1: estático
    float  valido   [[attribute(2)]];   // buffer 1: 1 = objeto, 0 = fondo
    float  pared    [[attribute(3)]];   // buffer 0: 1 = toca una pared
};

struct PiezaOut {
    float4 position [[position]];
    float2 uv;
    float  valido;      // interpolado: < 1 si el triángulo toca el fondo
    float  pared;       // interpolado: > 0 cerca de una pared
};

/// Interruptores de la vista de la pieza (buffer 0 del fragment). El mismo
/// struct existe en Swift (`PiezaUniforms` en Pieza.swift): si se cambia
/// uno, se cambia el otro en el mismo commit. `uint` y no `bool` para que
/// los tamaños coincidan sin sorpresas.
struct PiezaUniforms {
    uint resaltarParedes;
    uint marcarTraseras;
    uint usarMipmaps;       // R19: 1 = leer la foto con mipmaps
};

/// Vertex shader de la pieza: solo proyecta. Las posiciones ya están en el
/// mundo (las calculó la CPU con el núcleo), así que no hay matriz de modelo.
vertex PiezaOut vs_pieza(PiezaIn in [[stage_in]],
                         constant float4x4 &viewProjection [[buffer(2)]]) {
    PiezaOut out;
    out.position = viewProjection * float4(in.posicion, 1.0);
    out.uv = in.uv;
    out.valido = in.valido;
    out.pared = in.pared;
    return out;
}

/// Fragment shader de la pieza: la foto de color pegada como textura.
///
/// **Sin iluminación:** la luz ya está "pintada" en la foto. Si se volviera
/// a iluminar, las sombras saldrían dos veces y, peor, con la geometría
/// invertida, que es justo lo que la ilusión tiene que esconder.
///
/// **Fondo:** los índices de la rejilla no saben qué píxeles son fondo,
/// así que hay triángulos que unen un objeto con el fondo. La marca
/// `valido` vale 1 en los vértices de objetos y 0 en los de fondo; al
/// interpolarla, cualquier punto de un triángulo que toque el fondo queda
/// por debajo de 1, y se descarta.
///
/// **Paredes (R6):** la marca `pared` es por vértice (1 si el vértice toca
/// algún triángulo pared). Interpolada, es > 0 en las paredes y también en
/// una franja de los triángulos vecinos que comparten esos vértices: el
/// tinte es aproximado en el borde, y para la demo basta.
///
/// **Caras traseras:** `[[front_facing]]` dice si el triángulo se ve por
/// delante desde la cámara actual. La rejilla es antihoraria vista desde C;
/// cuando el visor se mueve tanto que un triángulo se ve "por detrás", su
/// orden se invierte y deja de ser cara frontal.
fragment float4 fs_pieza(PiezaOut in [[stage_in]],
                         bool deFrente [[front_facing]],
                         constant PiezaUniforms &u [[buffer(0)]],
                         texture2d<float> color [[texture(0)]]) {
    if (in.valido < 0.999) {
        discard_fragment();
    }
    // R19: cuando la pieza se ve de lado, un píxel de pantalla cubre muchos
    // píxeles de la foto (las baldosas del fondo del pasillo quedan
    // apretadas en la pared de la pirámide). Sin mipmaps se lee uno casi al
    // azar y aparece moiré; con mipmaps se lee el promedio del nivel que
    // corresponde. Desde C cada píxel cubre uno de la foto y se usa el
    // nivel 0: la autoprueba no cambia.
    constexpr sampler lineal(filter::linear, address::clamp_to_edge);
    constexpr sampler conMipmaps(filter::linear, mip_filter::linear, max_anisotropy(8),
                                 address::clamp_to_edge);
    float3 rgb = u.usarMipmaps != 0 ? color.sample(conMipmaps, in.uv).rgb
                                    : color.sample(lineal, in.uv).rgb;

    if (u.resaltarParedes != 0 && in.pared > 0.0) {
        rgb = mix(rgb, float3(1.0, 0.0, 0.0), 0.6);     // 60 % rojo
    }
    if (u.marcarTraseras != 0 && !deFrente) {
        rgb = mix(rgb, float3(0.1, 0.3, 1.0), 0.6);     // 60 % azul
    }
    return float4(rgb, 1.0);
}

// MARK: - Pieza como malla (G0 → G1, v0.4)

// lp> malla-uniforms-metal
/// Lo que necesita la malla transformada (buffer 3, vertex y fragment). El
/// mismo struct existe en Swift (`MallaUniforms` en PiezaMalla.swift): se
/// cambian los dos en el mismo commit.
struct MallaUniforms {
    float4x4 homografia;        // H en el mundo: T(C)·H·T(−C)
    float4x4 vistaProyeccion;   // la del visor (Uniforms.mvpMatrix trae el modelo pegado)
    float4x4 vistaProyeccionC;  // la de C, para mirar en la foto de distancia
    float4 centroC;             // xyz = C
    uint correccionQ;           // 1 = posición homogénea (lo correcto); 0 = dividir por q
    uint visibilidad;           // 1 = descartar lo que C no ve
    float margen;               // tolerancia relativa al comparar con la foto
    float dMin;                 // rango de distancias a C de todo lo que se dibuja (R30),
    float dMax;                 //   para la profundidad de la oclusión original
    float relleno[3];           // para que el tamaño sea múltiplo de 16
};
static_assert(sizeof(MallaUniforms) == 240, "MallaUniforms tiene que medir lo mismo que en Swift");
// lp< malla-uniforms-metal

/// Lo que sale de `vs_malla`: los atributos de G0 tal cual. Cuáles se
/// interpolan bien depende de cómo se entregue la posición (ver `vs_malla`).
struct MallaOut {
    float4 position [[position]];
    /// q ≥ 0: el rasterizador recorta lo que tiene q < 0 (no tiene imagen).
    float recorteQ [[clip_distance]] [1];
    float3 g0;          // posición de G0, en el mundo
    float3 normal;      // normal de G0
    float2 uv;
};

/// Lo mismo que `MallaOut`, visto desde el fragment shader. Metal no deja
/// que un `[[clip_distance]]` entre como `[[stage_in]]` (el recorte ya se
/// hizo); los demás campos se emparejan por nombre.
struct MallaFragmentoIn {
    float4 position [[position]];
    float3 g0;
    float3 normal;
    float2 uv;
};

// lp> vs-malla
/// Vertex shader de la malla: lleva cada vértice de G0 a G1 con la
/// homografía y lo proyecta con la cámara del visor.
///
/// **La posición va homogénea, sin dividir por q.** `H·X = (C·q + Y, q)` es
/// el punto de G1 en coordenadas homogéneas. Si se le pasa así al
/// rasterizador (`vistaProyeccion · H·X`), la GPU hace todo lo demás:
/// - **Interpola bien la textura.** La GPU interpola los atributos
///   linealmente en el espacio de recorte, antes de dividir por w. Ese
///   espacio es una transformación lineal de G0 (H y la proyección son
///   matrices), así que la UV, la normal y el punto de G0 salen lineales en
///   G0, que es lo correcto. Dividir aquí por q haría que se interpolaran
///   lineales en G1: la textura se tuerce dentro de cada triángulo.
/// - **Maneja el infinito.** Un triángulo con un vértice más cerca de C que
///   el plano que se va al infinito (q < 0) pasa por el infinito en G1. En
///   homogéneas es un triángulo normal; el recorte (`recorteQ = q ≥ 0`) se
///   queda con la parte que sí tiene imagen. En el pasillo pasa con la boca:
///   está a 2 m y el plano de fuga, a D/2 ≈ 2.05.
///
/// Con `correccionQ = 0` se divide a propósito, para ver la diferencia.
vertex MallaOut vs_malla(VertexIn in [[stage_in]],
                         constant Uniforms &uniforms [[buffer(1)]],
                         constant MallaUniforms &m [[buffer(3)]]) {
    float4 mundo = uniforms.modelMatrix * float4(in.position, 1.0);
    float4 h = m.homografia * mundo;            // (C·q + Y, q)

    MallaOut out;
    out.position = m.correccionQ != 0
        ? m.vistaProyeccion * h                              // homogénea
        : m.vistaProyeccion * float4(h.xyz / h.w, 1.0);      // dividida: interpola en G1
    out.recorteQ[0] = h.w;
    out.g0 = mundo.xyz;
    out.normal = (uniforms.modelMatrix * float4(in.normal, 0.0)).xyz;
    out.uv = in.uv;
    return out;
}
// lp< vs-malla

// lp> visibilidad-suave
/// ¿C ve el punto que está a distancia `d` de C, si la foto de distancia
/// guarda `dFoto` en un píxel vecino? 1 o 0. Un píxel de fondo
/// (`dFoto = 0`) no tiene nada: cuenta como "no se ve".
static float vePixel(texture2d<float> distanciaC, int2 pixel, int2 tam, float d, float margen) {
    float dFoto = distanciaC.read(uint2(clamp(pixel, int2(0), tam - 1))).r;
    return (dFoto > 0.0 && d <= dFoto * (1.0 + margen)) ? 1.0 : 0.0;
}

/// Qué fracción del punto ve C, de 0 a 1 (R25.1). Es el PCF de las
/// sombras (*percentage-closer filtering*): en vez de comparar con un solo
/// píxel de la foto de distancia y quedarse con sí o no, se compara con los
/// vecinos y se promedian las **respuestas** (no las distancias: promediar
/// distancias en un borde daría una distancia que no es de ningún objeto).
///
/// **Por qué pesos bilineales sobre 2×2 y no un promedio plano de 3×3.**
/// Se probaron los dos (bitácora, R25). Con los pesos bilineales:
/// - En el centro de un píxel de la foto el peso es todo de ese píxel: el
///   resultado es idéntico al de antes y la autoprueba desde C no se mueve.
/// - Entre dos centros la respuesta pasa de 0 a 1 en línea recta: el borde
///   se vuelve una rampa de un píxel de la foto en vez de un escalón.
/// El 3×3 plano reparte cada respuesta en 3 píxeles: el borde queda más
/// borroso y, peor, lo que está junto a un objeto que lo tapa nunca llega a
/// 1 (en el centro del píxel vecino da 6/9). Con alpha-to-coverage eso es
/// un halo: se ve el fondo negro a través de la superficie.
///
/// `uvFoto` va de 0 a 1 sobre la foto (fila 0 arriba). El centro del
/// píxel (i, j) está en (i + 0.5, j + 0.5) / tam: restar 0.5 deja el punto
/// en "coordenadas de centros", donde la parte entera dice cuál es el
/// vecino de arriba a la izquierda y la fraccionaria, cuánto pesa cada uno.
static float fraccionVisible(texture2d<float> distanciaC, float2 uvFoto, float d, float margen) {
    int2 tam = int2(distanciaC.get_width(), distanciaC.get_height());
    float2 p = uvFoto * float2(tam) - 0.5;
    float2 base = floor(p);
    float2 f = p - base;
    int2 b = int2(base);
    float v00 = vePixel(distanciaC, b,              tam, d, margen);
    float v10 = vePixel(distanciaC, b + int2(1, 0), tam, d, margen);
    float v01 = vePixel(distanciaC, b + int2(0, 1), tam, d, margen);
    float v11 = vePixel(distanciaC, b + int2(1, 1), tam, d, margen);
    return mix(mix(v00, v10, f.x), mix(v01, v11, f.x), f.y);
}
// lp< visibilidad-suave

// lp> fs-malla
/// Fragment shader de la malla: con el punto de G0 de este píxel (ya
/// interpolado bien, ver `vs_malla`), mira si C lo ve y lo pinta como en la
/// foto.
///
/// **Visibilidad.** H invierte el orden a lo largo de cada rayo: lo que C
/// no veía (la cara de atrás de la esfera, el piso debajo del cubo) quedaría
/// delante. Por eso solo se pinta lo que está en la foto: se proyecta el
/// punto de G0 con la cámara C y se compara su distancia a C con la foto de
/// distancia alrededor de ese píxel (`fraccionVisible`). Es un *shadow
/// map* visto desde C. Lo que cae fuera de la foto se descarta.
///
/// **Bordes suaves: la fracción va en el alfa, y el alfa va a la
/// cobertura.** El pipeline tiene *alpha-to-coverage* (ver
/// `PiezaMalla.crearPipeline`): con MSAA de 4 muestras, alfa = 0.5 pinta 2
/// de las 4 muestras del píxel y las otras 2 se quedan con lo que hay
/// detrás. Al resolver el MSAA el borde sale mezclado, sin mezcla alfa:
/// no importa el orden de dibujo y el z-buffer sigue funcionando por
/// muestra. Con alfa 0 no hay nada que pintar y se descarta.
///
/// **Luz pintada.** Se sombrea en G0 con `sombrear` y con la cámara en C
/// (el Renderer pone `scene.cameraPosition = C`): la luz no depende de la
/// forma de G1 ni de dónde esté el visor, igual que en la foto.
/// Lo común a `fs_malla` y `fs_malla_original`: el color sombreado en G0 y,
/// en el alfa, qué fracción del punto ve C. Alfa 0 = nada que pintar (quien
/// llama descarta).
static float4 colorMalla(MallaFragmentoIn in, constant Uniforms &uniforms, constant SceneUniforms &scene,
                         constant MallaUniforms &m, texture2d<float> textura, texture2d<float> distanciaC) {
    VertexOut g0;
    g0.position = in.position;
    g0.worldPosition = in.g0;
    g0.worldNormal = in.normal;
    g0.uv = in.uv;

    float cobertura = 1.0;      // sin el filtro de visibilidad, todo se pinta
    if (m.visibilidad != 0) {
        float4 clip = m.vistaProyeccionC * float4(g0.worldPosition, 1.0);
        if (clip.w <= 0.0) {
            return float4(0.0);
        }
        float2 ndc = clip.xy / clip.w;
        if (abs(ndc.x) > 1.0 || abs(ndc.y) > 1.0) {
            return float4(0.0);
        }
        // NDC → (0…1) sobre la foto, fila 0 arriba (como en `Rayos.swift`).
        float2 uvFoto = float2((ndc.x + 1.0) * 0.5, (1.0 - ndc.y) * 0.5);
        float d = distance(g0.worldPosition, m.centroC.xyz);
        cobertura = fraccionVisible(distanciaC, uvFoto, d, m.margen);
        if (cobertura <= 0.0) {
            return float4(0.0);
        }
    }
    return float4(sombrear(g0, uniforms, scene, textura, muestreoEscena), cobertura);
}

fragment float4 fs_malla(MallaFragmentoIn in [[stage_in]],
                         constant Uniforms &uniforms [[buffer(1)]],
                         constant SceneUniforms &scene [[buffer(2)]],
                         constant MallaUniforms &m [[buffer(3)]],
                         texture2d<float> textura [[texture(0)]],
                         texture2d<float> distanciaC [[texture(1)]]) {
    float4 color = colorMalla(in, uniforms, scene, m, textura, distanciaC);
    if (color.a <= 0.0) {
        discard_fragment();
    }
    return color;
}
// lp< fs-malla

// lp> fs-malla-original
/// La profundidad de la oclusión original: la misma cuenta que
/// `profundidadNormalizada` de `Core/Oclusion.swift` (ahí están las pruebas).
static float profundidadNormalizada(float d, float dMin, float dMax) {
    return 0.001 + 0.998 * saturate((d - dMin) / max(dMax - dMin, 1e-6));
}

/// Lo que devuelve `fs_malla_original`: el color y, además, la profundidad.
struct MallaConProfundidad {
    float4 color [[color(0)]];
    /// `[[depth(any)]]`: el fragment shader escribe la profundidad en vez de
    /// la que interpoló el rasterizador. Cuesta algo: la GPU ya no puede
    /// descartar fragmentos tapados **antes** de correr el shader (early-z),
    /// porque no sabe la profundidad hasta que el shader termina. Por eso es
    /// un pipeline aparte y la oclusión física no lo paga.
    float profundidad [[depth(any)]];
};

/// Oclusión original (R30): igual que `fs_malla`, pero el z-buffer recibe
/// la distancia del punto **en G0** (antes de invertir), normalizada. Así
/// ordena como la escena: lo que estaba más cerca de C gana, aunque en G1
/// haya quedado más lejos.
///
/// Por qué la distancia a C y no la z del visor: a lo largo de un rayo de C
/// la distancia ordena exactamente como la escena. Y como H deja fijo cada
/// rayo, dos puntos que el visor ve en el mismo píxel casi siempre vienen de
/// rayos de C cercanos, donde ese orden es el que importa.
fragment MallaConProfundidad fs_malla_original(MallaFragmentoIn in [[stage_in]],
                                               constant Uniforms &uniforms [[buffer(1)]],
                                               constant SceneUniforms &scene [[buffer(2)]],
                                               constant MallaUniforms &m [[buffer(3)]],
                                               texture2d<float> textura [[texture(0)]],
                                               texture2d<float> distanciaC [[texture(1)]]) {
    float4 color = colorMalla(in, uniforms, scene, m, textura, distanciaC);
    if (color.a <= 0.0) {
        discard_fragment();
    }
    MallaConProfundidad out;
    out.color = color;
    out.profundidad = profundidadNormalizada(distance(in.g0, m.centroC.xyz), m.dMin, m.dMax);
    return out;
}
// lp< fs-malla-original

// lp> fs-hueco
/// "Ver huecos" (R31): la geometría que cae dentro de la foto de C, toda de
/// magenta, sin mirar si C la ve.
///
/// Se dibuja **antes** que la pieza y sin escribir profundidad. Después la
/// pieza normal pinta encima todo lo que C sí vio. El magenta que sobrevive
/// es justo el hueco: hay geometría ahí, pero nada que C viera la tapa.
/// Lo que cae fuera de la foto no es pieza (C nunca apuntó ahí) y se
/// descarta.
///
/// Aproximado en los bordes: con MSAA, el borde de lo visible se mezcla con
/// el magenta de atrás.
fragment float4 fs_hueco(MallaFragmentoIn in [[stage_in]],
                         constant MallaUniforms &m [[buffer(3)]]) {
    float4 clip = m.vistaProyeccionC * float4(in.g0, 1.0);
    if (clip.w <= 0.0 || any(abs(clip.xy / clip.w) > 1.0)) {
        discard_fragment();
    }
    return float4(1.0, 0.0, 1.0, 1.0);
}
// lp< fs-hueco

// MARK: - Líneas del modo debug (R18)

// lp> lineas-metal
/// Un extremo de un segmento del modo debug. El mismo struct existe en
/// Swift (`VerticeLinea` en Lineas.swift): 32 bytes en los dos lados.
struct VerticeLinea {
    float4 posicion;    // xyz en el mundo, w = 1
    float4 color;       // RGBA; el alfa se mezcla con lo de atrás
};

struct LineaOut {
    float4 position [[position]];
    float4 color;
};

/// Sin vertex descriptor: cada invocación lee su vértice del buffer por
/// `vertex_id`. Con `drawPrimitives(.line, …)` Metal une los vértices de a
/// dos.
vertex LineaOut vs_linea(uint vid [[vertex_id]],
                         const device VerticeLinea *vertices [[buffer(0)]],
                         constant float4x4 &vistaProyeccion [[buffer(1)]]) {
    LineaOut out;
    out.position = vistaProyeccion * vertices[vid].posicion;
    out.color = vertices[vid].color;
    return out;
}

fragment float4 fs_linea(LineaOut in [[stage_in]]) {
    return in.color;
}
// lp< lineas-metal
