# bundungún --debate:<br>tres agentes discuten y el humano interviene

Continuación de [De Bundungún a LYCAEUM](deBundungunALycaeum.md).

## ¿Por qué?

*bundungún* abre varios agentes en la misma pantalla, pero no hablan entre ellos: para que uno conteste a otro hay que copiar y pegar. LYCAEUM resolvió el debate, pero tecleando en las ventanas de cada agente, y ese transporte es frágil: no hay una señal fiable de que un agente ha terminado y una petición de permiso bloquea el turno.

Además, poner a dos agentes a opinar no basta para que discutan. En la primera prueba se les preguntó si el código debe llevar comentarios cuando el porqué ya está en los artefactos de RUP. Sin haberse leído, **los dos eligieron la misma postura**, con ejemplos distintos. Eran dos redacciones parecidas, no un debate.

## ¿Qué?

`bundungun --debate` abre cuatro paneles: uno para el moderador y el humano, y uno para cada agente.

|Quién|Qué hace|Qué no hace|
|---|---|---|
|**Moderador**|Reparte los papeles, localiza el choque y pregunta a cada uno por su punto débil|No opina del tema, no busca consenso y no declara ganador|
|**Tres agentes**|Defienden un papel fijo: desde dónde miran y qué dejan de mirar|No salen de su papel para quedar bien|
|**Humano**|Plantea el tema, acepta o corrige los papeles e interviene antes de cada réplica|No tiene que pasar mensajes de uno a otro|

<div align=center>

|![Cuatro paneles: moderador y humano, Vibe, Claude y OpenCode](/images/docs/ai/bundungunDebateEjemplo4.png)
|-
|«Spiderman, Superman o El Chapulín Colorado?», tras la primera réplica

</div>

En la captura, cada agente defiende a un héroe con un criterio distinto: *el valor desnudo* (Vibe), *el coste personal* (OpenCode) y *el poder contenido* (Claude). El humano ha puesto un caso, un niño en un edificio en llamas y una sola llamada, y los tres han tenido que resolverlo. Arriba a la izquierda, el moderador ya ha convertido sus respuestas en las preguntas de la ronda siguiente.

**[Este debate, paso a paso](bundungunDebateEjemplo.md)**, con sus capturas, sus textos y el acta completa. Con un tema de programación: **[break y continue, a debate](bundungunDebateBreak.md)**.

De LYCAEUM conserva las ideas que funcionaban: papeles asignados, primera lectura a ciegas, moderador que provoca y la regla de buscar **tensión, no complementariedad**. Si el tema enumera tres opciones, cada papel defiende una. Si enumera dos, o es una pregunta de sí o no, dos papeles defienden respuestas opuestas y el tercero cuestiona lo que ambos dan por supuesto. Qué agente lleva cada papel se decide por sorteo.

## ¿Para qué?

Para decidir mejor, no para que decidan los agentes. Con papeles asignados, la misma pregunta sobre los comentarios dio otro resultado, sobre un caso concreto: una pasarela de pago que responde HTTP 200 aunque rechace el cobro.

|Papel|Defendía|Tuvo que ceder|
|---|---|---|
|**El purista**|Basta un buen nombre|El interior de la función puede cambiar y el nombre seguir intacto|
|**El recién llegado**|El aviso tiene que estar junto a la línea|No puede saber si el aviso sigue siendo cierto: debe apuntar a una prueba|
|**El escéptico**|Solo cuenta lo que se ejecuta|La prueba se puede «corregir» junto con el código: hace falta escribir el porqué en su mensaje de fallo|

Escribir el porqué en el mensaje de la prueba que falla no estaba en ninguna de las tres lecturas iniciales. Salió al tener que contestar.

Sirve para preguntas con más de una respuesta defendible: decisiones de diseño, normas de equipo, criterios de evaluación. No sirve para preguntas con respuesta comprobable: eso se comprueba.

## ¿Cómo?

```bash
bundungun --debate "¿Monolito o microservicios para tres personas?"
```

En Linux y en macOS. Instalación en [Linux](/docs/GNU.Linux/README.md#bundungun---debate) y en [macOS](/docs/macOS/README.md#bundungun---debate), y [código](/docs/GNU.Linux/bundungun/debate.py).

<div align=center>

|![](/images/docs/ai/bundungunDebate001.svg)
|-

</div>

### Cómo se lee

Cada panel, de arriba abajo, es la historia de un agente: su papel, su lectura a ciegas y sus réplicas. Cada réplica reúne la pregunta que le hacen, lo que haya dicho el humano y su respuesta. «Le preguntan» es siempre el moderador. El título de cada panel es el papel, de modo que se localiza enseguida a quién se refiere otro cuando lo nombra.

Las preguntas aparecen primero en el panel del moderador. Ahí las lee el humano antes de decidir si interviene.

Para seguir el debate se lee **en horizontal**: la misma ronda en los tres paneles antes de pasar a la siguiente.

Los tres escriben a la vez, no por orden. En la primera réplica contestan a lo dicho a ciegas; lo que se digan en esa réplica se contesta en la segunda. Nadie tiene la ventaja de hablar el último. A cambio, se parece más a un intercambio de cartas que a una conversación.

### Qué queda escrito

Cada debate deja un **acta** en Markdown: el tema, los papeles, lo que dice cada agente, las preguntas del moderador, las intervenciones del humano y el cierre. Se escribe sobre la marcha, así que un debate interrumpido conserva lo dicho hasta ese momento. Al terminar, el programa ofrece abrirla como página en el navegador.

El acta conserva lo que los paneles no dejan ver de un vistazo: el orden de las rondas. También permite volver meses después a una decisión y encontrar qué argumentos se descartaron y por qué.

### Cómo se transporta

Ningún agente escribe en la ventana de otro. Un programa llama a cada uno sin interfaz, espera su respuesta y la reparte en la ronda siguiente. Cada agente reanuda su propia conversación, de modo que recuerda lo que ya dijo. Los paneles solo muestran lo que el programa va guardando.

|En LYCAEUM|En `bundungun --debate`|
|---|---|
|Teclear en sesiones de `tmux`|Llamar al agente y esperar a que termine|
|`inotifywait` para saber si hay respuesta|El final del proceso es el final del turno|
|Papeles escritos a mano para cada dominio|El moderador los propone para cada tema y el humano los corrige|
|El humano lee el resultado|El humano interviene en medio|

### Qué hacer y qué evitar

- **Plantear la pregunta sin decir la postura propia.** Si la conocen, tienden a dar la razón.
- **Debatir sobre un caso concreto.** Con código o una situación delante, los argumentos se pueden refutar.
- **No incluir datos privados.** El texto llega a tres proveedores distintos.
- **No contar votos.** Los papeles están asignados: que dos coincidan no prueba nada. Lo que cuenta es qué tuvo que ceder cada uno y por qué.

### Límites

- El moderador también es un modelo y elige los papeles: un mal reparto da un mal debate. Por eso el humano los revisa antes de empezar.
- Uno de los agentes y el moderador son el mismo modelo, aunque en conversaciones separadas.
- Los agentes debaten de memoria, sin consultar fuentes. Los datos que citan hay que comprobarlos.
- Si un agente no contesta, el debate sigue con los otros dos y lo vuelve a intentar en la ronda siguiente. Con menos de dos, se para.
- OpenCode usa el mejor modelo que tenga disponible de la lista de `debate.py`: GLM 5.4, del plan de Z.ai, o uno gratuito si no lo hay. Al abrir el debate se dice cuál es y a quién llega el texto.

## ¿Y ahora qué?

- Dar a los agentes una carpeta para leer, de modo que discutan sobre código real.
- Comparar si dos réplicas bastan o si la segunda ya repite.
- Repetir con más temas la [comparación con un solo agente](bundungunDebateBreak.md#hacía-falta-un-debate): en la primera, las posturas fueron las mismas.
