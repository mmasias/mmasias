# break y continue, a debate

Segundo ejemplo de [bundungún --debate](bundungunDebate.md), con un tema de programación. El primero, más ligero, explica [cada paso del debate](bundungunDebateEjemplo.md).

## ¿Por qué?

«No uses `break`» es una norma habitual al aprender a programar y también una de las más discutidas después. Hay razones serias a favor y en contra: es la clase de pregunta para la que sirve un debate.

## ¿Qué?

Tres papeles y tres maneras de responder a la misma pregunta: **¿dónde debe quedar escrito por qué termina un bucle?**

|Papel|Responde|Su razón|No mira|
|---|---|---|---|
|**El lector cansado** (Vibe)|En el punto donde se decide|`break` y `continue` tienen destino fijo y evitan variables de más|Qué pasa cuando las salidas se multiplican|
|**El demostrador estricto** (OpenCode)|En la condición del bucle|Con una sola salida, al terminar se sabe qué se cumple|Lo que cuesta escribir y leer esa forma|
|**El enemigo del bucle** (Claude)|En el nombre de una función|Un `break` delata una búsqueda sin nombre|Que alguien tiene que escribir el bucle por debajo|

<div align=center>

|![Panel del moderador con los tres papeles](/images/docs/ai/bundungunDebateBreak1.png)
|-
|Reparto de papeles. El humano los acepta sin cambios

</div>

Los agentes usaron pseudocódigo, Python y C. Las tres posturas, traducidas aquí a Java con la misma búsqueda:

```java
// El lector cansado: se sale donde se decide
int i = 0;
while (i < datos.length) {
    if (datos[i] == buscado) {
        break;
    }
    i++;
}
```

```java
// El demostrador estricto: la condición dice por qué se sale
int i = 0;
boolean encontrado = false;
while (i < datos.length && !encontrado) {
    if (datos[i] == buscado) {
        encontrado = true;
    } else {
        i++;
    }
}
```

```java
// El enemigo del bucle: la operación tiene nombre y resultado
static int posicionDe(int buscado, int[] datos) {
    for (int i = 0; i < datos.length; i++) {
        if (datos[i] == buscado) {
            return i;
        }
    }
    return -1;
}
```

## ¿Para qué?

Para ver qué queda de cada norma cuando alguien la ataca con un caso. Ninguna de las tres sale intacta.

## ¿Cómo?

### 1. El primer choque

<div align=center>

|![Cuatro paneles: lecturas a ciegas y preguntas del moderador](/images/docs/ai/bundungunDebateBreak2.png)
|-
|Lecturas a ciegas y preguntas del moderador

</div>

El moderador busca el caso que cada uno ha evitado:

- **Al lector cansado**, que puso un ejemplo con un solo `break`: «Pon ahora el mismo bucle tres años después, con cuatro break y dos continue repartidos en ochenta líneas».
- **Al demostrador estricto**, que dice que con `break` no se sabe por qué se salió: «En la versión con break basta mirar si i < n».
- **Al enemigo del bucle**, que propuso una función ya hecha: «alguien escribió esa parada por debajo, y a esa persona no le has dicho nada».

### 2. Los casos que hacen ceder

|Caso|A quién complica|Por qué|
|---|---|---|
|**Varias salidas en un cuerpo largo**|Al lector cansado|Tras el bucle solo se sabe que terminó, no qué rama lo terminó|
|**Un `continue` que se salta el `i++` de un `while`**|Al lector cansado|El bucle puede no terminar nunca. «Destino fijo» no evita leer el cuerpo|
|**Cinco motivos para parar**|Al demostrador estricto|Propone un solo estado con nombre, `mientras motivo = buscando`, en lugar de cinco banderas. Pero que «hallado» sea verdad lo sigue sosteniendo el cuerpo|
|**Leer de un *socket* que falla a mitad**|Al demostrador estricto|Tiene que proteger cada paso con una condición: «El salto es más barato y no lo niego; lo excluyo por regla»|
|**Escribir la función por dentro**|Al enemigo del bucle|Su `return` es «una salida anticipada, pariente directa del `break`»|
|**Un `return` nuevo que no cierra un recurso**|Al enemigo del bucle|«el contrato promete resultados, no limpieza»|

### 3. El humano introduce una medida

<div align=center>

|![Cuatro paneles con la primera réplica y la intervención del humano](/images/docs/ai/bundungunDebateBreak3.png)
|-
|Antes de la segunda réplica, el humano escribe: «Introduzcamos el concepto de complejidad ciclomática en el análisis»

</div>

Parecía que una medida podía decidir. Los tres contestan que no y **ninguno la usa a su favor**:

- **El lector cansado:** «Sirve de alarma, no de regla».
- **El demostrador estricto:** «no me da la razón. Mis guardas también son decisiones; puedo salir peor que el break».
- **El enemigo del bucle:** «Cuenta decisiones, no saltos: el `if` suma, el `break` no».

La cuenta se puede comprobar con el código de arriba. Contando cada condición simple y sumando uno:

|Versión|Condiciones|Complejidad|
|---|---|---|
|Con `break`|`i < datos.length`, `datos[i] == buscado`|3|
|Con bandera|`i < datos.length`, `!encontrado`, `datos[i] == buscado`|4|
|Con función y `return`|`i < datos.length`, `datos[i] == buscado`|3|

La versión que sigue la norma estricta es la que da un número mayor. Eso no la hace peor: la medida cuenta caminos y no dice nada de lo que se sabe al salir del bucle.

### 4. Qué queda en pie

El moderador no declara ganador. De lo que cedió cada uno se puede sacar una lectura práctica, que ya no es del debate sino de este artículo:

- Si el motivo de salida cabe de forma natural en la condición, ahí se lee mejor.
- Si el bucle solo busca, filtra o acumula, merece ser una función con nombre.
- Un `break` en un cuerpo corto, con una sola salida, es defendible. Con varias, hay que releer el cuerpo entero.
- Un `continue` que pueda saltarse el avance del bucle es un error esperando su momento.

El punto más útil del cierre es lo que nadie cuestionó: los tres dieron por hecho que la garantía se obtiene **leyendo** el código. «Nadie planteó que pudieran sostenerla las pruebas o las herramientas».

### ¿Hacía falta un debate?

La misma pregunta se le hizo después a un solo agente, sin que viera el debate: tres posturas enfrentadas, un ataque a cada una y qué queda en pie. Tardó 39 segundos; el debate, unos cuatro minutos.

|Un solo agente|El debate|
|---|---|
|Las mismas tres posturas y los dos ataques principales: el `continue` que se salta el avance y el `return` como otro salto|Eso mismo y, al haber réplica, la respuesta a cada ataque|
|Distingue el `for`, donde `continue` sí ejecuta el avance, del `while`, donde no|No lo distingue|
|Señala que nadie dice para qué lector se escribe: quien empieza y quien lleva diez años no tropiezan en el mismo sitio|No lo plantea|
|No llega a ellos|El estado con nombre, los recursos sin cerrar y la complejidad ciclomática, que puso el humano|

Es una sola prueba y no del todo equilibrada: el agente único recibió el guion del debate, pero no las intervenciones del humano. Aun así orienta: **para conocer las posturas basta un agente; el debate compensa cuando alguien va a intervenir** y quiere ver qué aguanta.

### Un defecto que descubrió este debate

Al final, el humano escribió «Introduce el ruido que generan en las pruebas» y nadie contestó. Lo último que se escribía llegaba solo al moderador, que lo anotó como pendiente. Era una buena pregunta: cada forma exige casos de prueba distintos.

El programa ya está corregido: si se escribe algo antes del cierre, los tres contestan en una ronda más.

## ¿Y ahora qué?

- [Acta completa del debate](bundungunDebateBreakActa.md), con todos los textos.
- Para trabajar en clase: escribir las pruebas de las tres versiones de la búsqueda y comparar cuántos casos pide cada una. Es la pregunta que quedó sin respuesta.
- [Cómo funciona bundungún --debate](bundungunDebate.md).
