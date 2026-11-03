# Reverspectivas multiobjeto: estrategias de inversión

Oct 19, 2026 · @Santi

## Resumen y pregunta de investigación

El proyecto genera reverspectivas automáticamente a partir de escenas 3D con varios objetos y mide si la geometría predice cuándo se rompe la ilusión. Se comparan tres estrategias de inversión: pivote global, pivote por objeto e híbrida.

Una reverspectiva es una estructura físicamente cóncava que el sistema visual interpreta como una escena convexa; cuando el observador se mueve de lado, la escena parece girar y "seguirlo" ([Papathomas, 2007](https://pubmed.ncbi.nlm.nih.gov/18073052/); [Papathomas y Hughes, 2019](https://doi.org/10.3390/vision3040063)). La literatura coincide en que la perspectiva pintada domina sobre la disparidad binocular que especifica la forma física real ([Rogers y Hughes, 2026](https://doi.org/10.1177/20416695261434802)). Rogers, Hughes y Papathomas (ECVP 2024) mostraron con reverspectivas virtuales y seguimiento de cabeza que la perspectiva junto con el paralaje de movimiento anulan la disparidad.

**Pregunta:** en reverspectivas generadas automáticamente a partir de escenas 3D de varios objetos, ¿el rango de visión que predice la simulación geométrica (θ\_max, el ángulo hasta el que no se ven paredes ni caras traseras) coincide con el ángulo en que las personas reportan que se rompe la ilusión? ¿Y esa relación cambia según la estrategia de inversión?

Es una comparación "predicho contra medido": tiene valor aunque no coincidan, porque mostraría que la geometría por sí sola no predice la percepción.

## Antecedentes y estado del arte

Varios objetos en una reverspectiva no es nuevo; lo nuevo es comparar estrategias de inversión automática para escenas arbitrarias y medir si la geometría predice la percepción.

| Trabajo | Qué hace | Qué deja abierto |
| --- | --- | --- |
| [Papathomas y Hughes (2019)](https://doi.org/10.3390/vision3040063) | Revisión de las reverspectivas de Hughes; la primera fue *Sticking-out Room* (1964) | Obras hechas a mano |
| [Papathomas et al. (2012)](https://doi.org/10.1068/i0478sas) | Cajas con tres tipos de perspectiva en una misma obra producen "movimiento diferencial" | Una sola obra, diseñada a mano |
| [Ito, Kanamori, Mitani y Fukui (2013)](https://www.cgg.cs.tsukuba.ac.jp/projects/2011/reverspective/modeling_of_reverse_perspective_objects.pdf) | Generan reverspectivas desde cualquier modelo poligonal; pueden invertir solo partes elegidas; validan con papercraft | No comparan estrategias ni miden el rango de visión en escenas de varios objetos |
| [Takeuchi et al. (2018)](https://conference.vrsj.org/ac2018/program2018/pdf/11B-5.pdf) | Muestran el modelo de Ito en un casco de VR | Un solo modelo; reporte sin revisión por pares |
| Rogers, Hughes y Papathomas (ECVP 2024, póster 242) | Reverspectivas virtuales a 130 y 318 cm, dos tamaños, disparidad cruzada/nula/no cruzada, con y sin seguimiento de cabeza. Con paralaje, la profundidad invertida domina "abrumadoramente" | Solo la geometría clásica de Hughes (troncos de pirámide) |
| [Rogers y Hughes (2026)](https://doi.org/10.1177/20416695261434802) | La perspectiva domina sobre la disparidad a más de 50–100 cm | Teoría y piezas de Hughes |
| [Mori y Hayashi (2023)](https://www.jstage.jst.go.jp/article/jssd/70/0/70_106/_article/-char/ja/); Hayashi (2024) | Letras con perspectiva inversa cortadas con láser, también en palabras | Aplicación a avisos, sin modelo predictivo |

En búsquedas web del 19 de octubre de 2026 no encontramos trabajos que comparen pivote global contra pivote por objeto.

## Estrategias de inversión

Todas las estrategias mueven cada punto solo a lo largo de su rayo desde la cámara de referencia C; por eso, vista desde C, la reverspectiva es idéntica a la escena original. Lo que cambia es dónde se pone el pivote.

&#91;image: Inversión de profundidad a lo largo de los rayos de C\]

| Estrategia | Pivote | Qué pasa con el orden entre objetos | Hipótesis |
| --- | --- | --- | --- |
| A. Global | Un solo plano: la mediana de profundidad de toda la escena | Se invierte: el objeto cercano queda lejos | Perspectiva global coherente, pero saltos grandes ("paredes") entre objetos y menor rango lateral |
| B. Por objeto | Uno por objeto: su propia mediana | Se conserva: cada objeto mantiene su distancia promedio | Saltos menores y mayor rango lateral; posibles contradicciones de perspectiva entre objetos |
| C. Híbrida | Uno por objeto para el relieve (factor s\_relieve), y el orden entre objetos se invierte con un factor propio (s\_orden) | Se invierte en parte: valores intermedios de s\_orden | Intermedia; sirve para separar el efecto local del global |

**Las tres estrategias en una sola fórmula.** Con un solo factor s, "pivote por objeto + invertir el orden entre objetos" da exactamente lo mismo que el pivote global: D + (D − d\_b)·s + (d\_b − d)·s = D + (D − d)·s. Por eso la híbrida se define con dos factores:

```latex
d' = \left[ D + (D - d_b^{(k)})\, s_{orden} \right] + (d_b^{(k)} - d)\, s_{relieve}
```

D es la mediana global y d\_b^(k) la mediana del objeto k. Con s\_orden = s\_relieve sale la estrategia global; con s\_orden = −1 cada objeto se queda en su distancia promedio y sale la estrategia por objeto. La híbrida son los valores intermedios (por ejemplo s\_orden = 0.5), y eso es lo que permite separar el efecto local del global.

&#91;image: Vista superior: pivote global contra pivote por objeto\]

## Pipeline técnico

El pipeline va de una escena 3D a una reverspectiva evaluada en tres fases: generación (Swift + Metal), simulación (Metal) y visor para el estudio (Swift + Metal en Apple Vision Pro).

&#91;image: Pipeline de escena 3D a reverspectiva evaluada\]

### Fase 1: escena 3D → malla invertida

**Entrada:** escena 3D con varios objetos (cada uno con un ID), cámara de referencia C (pose y FOV), factor de compresión s y estrategia.

1. **Tres fotos desde C** (Metal, en una sola pasada que escribe tres imágenes a la vez; la escena se carga desde un archivo USDZ u OBJ con ModelIO). Cada "mapa" es una imagen que guarda un dato por píxel:
   - color(u,v): el render normal con sombreado y sombras; será la textura.
   - d(u,v): la distancia de C a lo que se ve en ese píxel, escrita por el shader en una imagen de floats de 32 bits (no el z-buffer, que no es lineal).
   - id(u,v): qué objeto se ve en ese píxel.
   - Lo que C no ve no aparece en los mapas, así que la visibilidad queda resuelta.
2. **Inversión sobre el rayo.** Para cada píxel, con r(u,v) el rayo de C:
   - Global: d\_b es la mediana de toda la escena. Por objeto: d\_b,i es la mediana de cada objeto según id(u,v).
   - Restricción: d' tiene que quedar delante del plano cercano, es decir d < d\_b(1+s)/s.
3. **Malla:** una cuadrícula con un vértice por píxel (o por bloque), triangulada.
4. **Paredes:** donde la profundidad salta (bordes entre objetos o con el fondo), los triángulos que unen ambos lados quedan alineados con el rayo de C. Son invisibles desde C y visibles al moverse. Se detectan con un umbral sobre el salto de d', se rellenan con color neutro o textura estirada, y se mide cuánto se ven.
5. **Textura:** las coordenadas UV de cada vértice son directamente (u,v) sobre color(u,v); no hay que desplegar nada.
6. **Salida:** cuadrícula simplificada, exportada como OBJ/USDZ con la textura en PNG.

```latex
d'(u,v) = d_b + \bigl(d_b - d(u,v)\bigr)\, s, \qquad p'(u,v) = o_C + r(u,v)\, d'(u,v)
```

**MVP (semana 1):** tres cubos a distintas profundidades, mapas de 256×256, inversión global con s = 1, abierta en el visor de Metal moviendo la cámara.

- [ ] Decidir si el shader escribe la distancia a lo largo del rayo (radial) o a lo largo del eje de la cámara; la fórmula de inversión usa la del rayo.

### Fase 2: simulación del rango de visión (θ\_max)

En Metal se mueve una cámara lateralmente desde C, se renderiza con un ID por triángulo y se calcula el porcentaje de píxeles que muestran paredes o caras traseras (normal · dirección de vista > 0). θ\_max es el ángulo donde ese porcentaje supera un umbral, por ejemplo 1 %. Sale una curva por estrategia sin necesitar personas.

### Fase 3: visor para el estudio

- **Apple Vision Pro** (laboratorio Colivri) con Swift + Metal (Compositor Services) o RealityKit: el casco da seguimiento de cabeza y disparidad binocular, el conflicto que produce la ilusión en la vida real.
- **En el Mac, para desarrollo:** posición de la cabeza estimada con la cámara usando el framework Vision, o una trayectoria de cámara simulada.
- La app registra el ángulo lateral de la cabeza en cada instante para el estudio.

## Metodología del estudio con personas

Cada persona se mueve de lado frente a la escena virtual en el Vision Pro y avisa cuándo se rompe la ilusión; ese ángulo se compara con el θ\_max simulado de la misma escena y estrategia.

- **Participantes:** 8 a 10.
- **Condiciones:** 3 estrategias (global, por objeto, híbrida) × 2–3 escenas, en orden aleatorio.
- **Tarea:** desde la posición de C, moverse lentamente hacia un lado y presionar un botón cuando la escena deje de "seguir" y se vea su forma real. Varias repeticiones por condición, porque la ilusión es biestable.
- **Métrica principal:** ángulo lateral de la cabeza al presionar el botón, registrado por el casco.
- **Métrica secundaria:** fuerza del efecto de seguimiento en escala Likert de 1 a 7.
- **Análisis:** ángulo medido contra θ\_max predicho, por estrategia. Una sola gráfica de dispersión con la diagonal de coincidencia.
- **Sesiones** de menos de 15 minutos, con descansos.

* [ ] Preguntar en Colivri por la reserva del Vision Pro y si el estudio requiere aval de ética.

## Plan de 8 semanas

Cada semana termina en algo que funciona; el punto de control es la semana 3, cuando la ilusión tiene que verse ya en el casco.

1. **Semana 1 — MVP de la Fase 1:** tres cubos, inversión global, malla en el visor de Metal del Mac.
2. **Semana 2 — Estrategias:** pivote por objeto e híbrido; manejo de paredes; primera escena real de varios objetos.
3. **Semana 3 — Punto de control:** la escena en el Vision Pro con seguimiento de cabeza. Si la ilusión no se ve, se simplifica la escena hacia geometrías tipo Hughes antes de seguir.
4. **Semana 4 — Simulación:** θ\_max automático en Metal para cada estrategia y escena.
5. **Semana 5 — App del estudio:** registro del ángulo de cabeza, botón de respuesta, orden aleatorio de condiciones, exportación a CSV.
6. **Semana 6 — Estudio:** piloto con 2 personas, ajuste, y estudio con 8–10.
7. **Semana 7 — Análisis:** gráfica medido contra predicho por estrategia.
8. **Semana 8 — Cierre:** informe, demo en vivo y video de respaldo.

## Riesgos y mitigación

| Riesgo | Mitigación |
| --- | --- |
| No conseguir el Vision Pro a tiempo | Probar en el Mac con seguimiento de cabeza por cámara; reservar desde la semana 1 |
| La ilusión no se ve en escenas complejas | Punto de control en la semana 3; simplificar hacia geometrías tipo Hughes, con perspectiva fuerte (líneas, ventanas) |
| Paredes muy visibles con pivote global | Es un resultado medible, no un fallo: entra en θ\_max |
| El estudio con personas requiere aval de ética | Preguntar en la semana 1; si tarda, el resultado de simulación sigue siendo entregable |
| Fatiga de los participantes | Sesiones de menos de 15 minutos, con descansos |
| Que alguien publique algo parecido | La pregunta "predicho contra medido" y las escenas arbitrarias siguen diferenciando el trabajo |

## Pendientes

- [ ] Revisar en [Google Scholar](https://scholar.google.com/scholar?q=%22Modeling+of+Reverse+Perspective+Objects%22) quién cita a Ito et al. (2013) y anotar fecha y términos de búsqueda.
- [ ] Revisar el trabajo relacionado de [CiNii](https://cir.nii.ac.jp/crid/1050282812434541568): perspectiva inversa en gráficos 3D aplicada solo a algunos objetos de la escena.
- [ ] Confirmar volumen y páginas de Rogers y Gyani (2010).
- [ ] Conseguir el enlace del póster 242 de ECVP 2024.

## Referencias

- Hayashi, T. (2024). 逆遠近錯視を用いた立体錯視看板. 光学, 53(1), 27–29.
- Ito, H., Kanamori, Y., Mitani, J., y Fukui, Y. (2013). Modeling of Reverse Perspective Objects (逆遠近感を利用した錯視立体図形のモデリング). 芸術科学会論文誌, 12(3), 143–151. [PDF](https://www.cgg.cs.tsukuba.ac.jp/projects/2011/reverspective/modeling_of_reverse_perspective_objects.pdf)
- Mori, K., y Hayashi, T. (2023). 逆遠近錯視を用いた立体サイネージの研究: アルファベット立体文字の制作. 日本デザイン学会研究発表大会概要集, 70. [J-STAGE](https://www.jstage.jst.go.jp/article/jssd/70/0/70_106/_article/-char/ja/)
- Papathomas, T. V. (2007). Art pieces that 'move' in our minds — an explanation of illusory motion based on depth reversal. Spatial Vision, 21, 79–95.
- Papathomas, T. V., Baker, N., Yeshua, A. S., Zhuang, X., y Ng, A. (2012). The Ingenious Mr Hughes: Combining Forced, Flat, and Reverse Perspective All in One Art Piece to Pit Objects against Surfaces. i-Perception, 3. [doi](https://doi.org/10.1068/i0478sas)
- Papathomas, T. V., y Hughes, P. (2019). Hughes's Reverspectives: Radical Uses of Linear Perspective on Non-Coplanar Surfaces. Vision, 3(4), 63. [doi](https://doi.org/10.3390/vision3040063)
- Rogers, B., y Gyani, A. (2010). Binocular disparities, motion parallax, and geometric perspective in Patrick Hughes's 'Reverspectives': Theoretical analysis and empirical findings. Perception, 39. [doi](https://doi.org/10.1068/p6583)
- Rogers, B., y Hughes, P. (2023). The turn of the dice: Patrick Hughes' Hollow Dice and Reverspectives. i-Perception, 14. [doi](https://doi.org/10.1177/20416695231165623)
- Rogers, B., Hughes, P., y Papathomas, T. (2024). Depth reversals in Patrick Hughes' Reverspectives: a flippin' problem. ECVP 2024, Poster Session 4, póster 242.
- Rogers, B., y Hughes, P. (2024). Virtual Reverspectives, Hollow Dice and other 3-D structures. ECVP 2024, Illusion Night. [PDF](https://ecvp2024.abdn.ac.uk/wp-content/uploads/sites/23/2024/08/Illusion_night_abstracts.pdf)
- Rogers, B., y Hughes, P. (2026). "Solid Hollows" and "Reverspectives": Similarities and differences. i-Perception, 17(2). [doi](https://doi.org/10.1177/20416695261434802)
- Takeuchi et al. (2018). VRSJ AC2018, sesión 11B-5 (sin revisión por pares). [PDF](https://conference.vrsj.org/ac2018/program2018/pdf/11B-5.pdf)

Los diagramas de este documento son originales.
