# Un debate paso a paso:<br>¿Spiderman, Superman o El Chapulín Colorado?

Ejemplo completo de [bundungún --debate](bundungunDebate.md).

## ¿Por qué?

El artículo explica las reglas. Aquí se ven funcionando en un debate real, con sus capturas y sus textos. El tema es ligero a propósito: no hace falta conocer un proyecto para juzgar si un argumento se sostiene.

## ¿Qué?

Un debate completo, de unos doce minutos, con dos intervenciones del humano. Cada una cambia lo que viene después:

|Momento|Qué escribe el humano|Qué provoca|
|---|---|---|
|Al revisar los papeles|«Que el del Chapulín no se refugie en que hace gracia: que defienda que es mejor héroe»|El moderador rehace los tres papeles|
|Antes de la primera réplica|«Un edificio arde, hay un niño dentro y solo pueden avisar a uno: ¿a quién llaman y qué pasa cuando llega?»|Los tres criterios se ponen a prueba con el mismo caso y los tres acaban cediendo|

## ¿Para qué?

Para reconocer, en un caso concreto, qué aporta cada pieza: los papeles, la lectura a ciegas, las preguntas del moderador y el turno del humano.

## ¿Cómo?

### 1. Se plantea el tema

```bash
bundungun --debate "Spiderman, Superman o El Chapulín Colorado?"
```

La pregunta no dice qué prefiere quien la hace. Como enumera tres opciones, el moderador asigna un defensor a cada una. Qué agente lleva cada papel se decide por sorteo.

### 2. El humano corrige los papeles

<div align=center>

|![Panel del moderador con los tres papeles y la corrección del humano escrita](/images/docs/ai/bundungunDebateEjemplo1.png)
|-
|Primera propuesta del moderador y corrección del humano

</div>

Cada papel dice qué defiende y también **qué no mira**. Ese punto ciego es deliberado: por ahí vendrán las preguntas.

El primer defensor del Chapulín tenía una salida fácil: «uno del que te puedes reír le devuelve la valentía a cualquiera». Habla del efecto que causa el personaje, no de si es mejor héroe. La corrección le cierra esa salida antes de empezar.

<div align=center>

|![Panel del moderador con los papeles rehechos](/images/docs/ai/bundungunDebateEjemplo2.png)
|-
|Papeles definitivos, después de la corrección

</div>

|Papel|Defiende a|Su criterio|No mira|
|---|---|---|---|
|**El valor desnudo** (Vibe)|El Chapulín|La distancia entre los medios que se tienen y el peligro que se acepta|La eficacia|
|**El coste personal** (OpenCode)|Spiderman|Lo que se pierde al hacer lo correcto|Los resultados|
|**El poder contenido** (Claude)|Superman|Lo que hace alguien a quien casi nadie puede obligar a nada|El mérito del esfuerzo|

Ya no se discute qué personaje gusta más, sino **qué prueba que alguien es un héroe**. Son tres criterios incompatibles y eso es lo que permite el debate.

### 3. Los tres escriben a ciegas

<div align=center>

|![Cuatro paneles: las tres lecturas a ciegas y las preguntas del moderador](/images/docs/ai/bundungunDebateEjemplo3.png)
|-
|Las tres lecturas a ciegas y, arriba a la izquierda, dónde chocan y qué se pregunta a cada uno

</div>

Cada agente escribe sin haber leído a los otros. Después, el moderador localiza el choque y busca el punto débil de cada uno en lo que ese agente acaba de escribir:

- **Al valor desnudo:** «si el heroísmo crece cuanto peores son los medios, el Chapulín sería menos héroe el día que aprendiera a pelear bien».
- **Al coste personal:** «¿Qué admiras entonces, que ayude o que sufra?».
- **Al poder contenido:** «en tu propio ejemplo Superman se contiene, el dictador sigue en su sitio y un pueblo se queda sin comida. ¿Quién paga esa contención, él o los que pasan hambre?».

### 4. El humano pone un caso

El humano lee las preguntas antes de que nadie las conteste y decide si interviene. Aquí escribe:

> Un edificio arde, hay un niño dentro y solo pueden avisar a uno: ¿a quién llaman y qué pasa cuando llega?

No es una opinión, es un **caso**. A una opinión se le puede dar la razón por cortesía; un caso hay que resolverlo. Además apunta a la vez a los tres puntos ciegos, porque ninguno de los tres criterios mide si el niño se salva.

### 5. Primera réplica

<div align=center>

|![Cuatro paneles: cada réplica con la pregunta, la intervención del humano y la respuesta](/images/docs/ai/bundungunDebateEjemplo4.png)
|-
|Cada panel reúne la pregunta, la intervención del humano y la respuesta

</div>

Cada uno llama a su personaje, pero ya con problemas:

- **El valor desnudo** llama al Chapulín y reconoce que no sabe «qué pasará al llegar ni si salvará al niño».
- **El coste personal** llama a Spiderman y acepta que, si llega tarde por cubrir un turno, «el niño lo paga también».
- **El poder contenido** llama a Superman y admite que eso «demuestra quién es más útil, no quién es más héroe».

El moderador recoge esas tres frases y las convierte en las preguntas siguientes. Al primero: «¿Se lo dirías así a su madre, en la puerta del edificio, sabiendo que podías avisar a otro?». Al segundo: «¿desde cuándo el sacrificio de un héroe lo puede poner otro?». Al tercero: «¿qué defiendes: a un héroe o a un servicio de emergencias muy bueno?».

### 6. Segunda réplica

<div align=center>

|![Cuatro paneles con la segunda réplica](/images/docs/ai/bundungunDebateEjemplo5.png)
|-
|Segunda réplica: el humano no interviene y deja que contesten

</div>

Esta vez el humano pulsa Intro sin escribir: las preguntas ya van donde interesa. Los tres ceden:

|Papel|A ciegas decía|Termina cediendo|
|---|---|---|
|**El valor desnudo**|La distancia entre medios y peligro «es la medida exacta de su heroísmo»|«cambiaría el nombre: llamaría a Superman»; su criterio es «una medida parcial de la valentía»|
|**El coste personal**|«A mí solo me importa cuánto le queda por perder»|«el sacrificio de un héroe no puede cargarse a quien no lo eligió»|
|**El poder contenido**|La contención de Superman es lo que «significa algo»|«Durante el rescate, mi criterio casi no tiene nada que decir»|

Ceder no es rendirse. El tercero, por ejemplo, conserva una parte: el mérito que defiende no le sirve al niño dentro del fuego, «le sirve a la ciudad que mañana seguirá viviendo junto a alguien así».

### 7. El cierre

<div align=center>

|![Panel del moderador con el cierre en cuatro puntos](/images/docs/ai/bundungunDebateEjemplo6.png)
|-
|El moderador cierra sin declarar ganador

</div>

El tercer punto es el que más cuesta ver desde dentro: los tres dieron por supuesto que el heroísmo es un mérito de quien ayuda. «Nadie defendió que pudiera medirse desde quien recibe la ayuda, aunque el incendio apuntaba ahí».

La pregunta inicial era qué héroe elegir. La final es otra: **¿a quien llamarías con el niño dentro o a quien más admiras, aunque no fuera tu llamada?** La respuesta le toca al humano.

### Qué hacer y qué evitar

- **Leer el punto ciego de cada papel** antes de aceptarlo. Si uno tiene una salida fácil, se le cierra ahí.
- **Intervenir con un caso, no con una opinión.** El mejor es el que incomoda a los tres.
- **Callar también es una opción.** Si las preguntas del moderador ya aprietan, basta con Intro.
- **Comprobar los datos.** En su lectura a ciegas, *el valor desnudo* dice que el Chapulín responde al «¡Sssssss!». La llamada de la serie es «Oh, ¿y ahora quién podrá defenderme?». Nadie en la mesa lo corrigió: un debate pone a prueba los argumentos, no los datos.

## ¿Y ahora qué?

- [Acta completa del debate](bundungunDebateEjemploActa.md), con todos los textos.
- [break y continue, a debate](bundungunDebateBreak.md): otro ejemplo, con un tema de programación.
- [Cómo funciona bundungún --debate](bundungunDebate.md).
