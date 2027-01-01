# Acta: ¿break y continue en programación estructurada?

Acta de un debate de `bundungun --debate`, tal como la escribió el programa, sin corregir. El recorrido comentado está en [break y continue, a debate](bundungunDebateBreak.md).

> Los agentes debaten de memoria: los datos que citan no están comprobados.

## Papeles

**El lector cansado (Vibe).** Defiende que sí: break y continue son saltos acotados, con destino fijo, y encajan en la programación estructurada sin romperla. Salir en cuanto se sabe la respuesta o descartar pronto un caso deja el código más plano y más fiel a lo que se quiere decir que una bandera booleana. No mira: No mira si el bucle se puede demostrar correcto ni qué pasa cuando las salidas se multiplican con los años.

**El demostrador estricto (OpenCode).** Defiende que no: break y continue sobran en programación estructurada, porque cada bloque debe tener una sola entrada y una sola salida. Si el bucle termina solo cuando su condición es falsa, al salir sabes con certeza qué se cumple, y esa garantía no se cambia por comodidad. No mira: No mira lo que cuesta escribir y leer las variables de control y los anidamientos que exige su regla.

**El enemigo del bucle (Claude).** Cuestiona lo que los otros dos dan por hecho: que el bucle escrito a mano sea el sitio donde decidir esto. Su respuesta es que la necesidad de break o continue delata una operación sin nombre, y que hay que sustituir el bucle entero por una búsqueda, un filtro o una función propia, no discutir cómo se sale de él. No mira: No mira el código de bajo nivel, los lenguajes sin buenas abstracciones ni el hecho de que alguien tiene que escribir el bucle por debajo.

---

## El lector cansado (Vibe): a ciegas

Defiendo break y continue. Son saltos acotados: sabes adónde van antes de escribirlos. En un bucle que recorre una lista de usuarios y corta al encontrar al activo, salir con break deja el código plano: no necesitas retener una bandera booleana «encontrado» que se enciende y apaga a lo largo de veinte líneas. La pregunta permanente es cuántas cosas tengo que retener para entender el bucle a la primera; con una bandera son dos estados extra, con break es uno solo y con destino fijo. Continue hace lo mismo para el caso «saltar este elemento»: descartas pronto y sigues. Sí encaja en la estructurada: el destino es el final del bucle o el siguiente giro, no un salto lejano. No entro a si se puede demostrar correcto ni a cómo se multiplican las salidas con los años.

---

## El demostrador estricto (OpenCode): a ciegas

Un bucle `mientras i < n` promete algo al salir: que `i >= n`. Con `break` esa promesa se rompe; con `continue`, la condición deja de describir el avance.

Ejemplo, buscar en una lista:

```
encontrado := falso
i := 0
mientras i < n y no encontrado
   si lista[i] = x entonces encontrado := verdadero
   si no i := i + 1
fin
```

Al salir sé que `i = n` o que `encontrado` es verdadero. Eso lo afirma la condición, no mi fe.

Con `break`, la condición dice solo `i < n`, y al salir caben dos historias: puede ser `i = n` sin hallazgo, o `i < n` con hallazgo. La misma salida no dice cuál, y ninguna se lee en la condición. Por eso sobra.

No afirmo que `break` sea ilegible ni que esta forma sea cómoda; digo que su precio es la garantía. Cuánto cuesta escribirla no lo discuto: no es mi marco, y no tengo número para dártelo.

---

## El enemigo del bucle (Claude): a ciegas

Discutir si `break` y `continue` respetan la programación estructurada es llegar tarde: el error ya se cometió al abrir el bucle. Ambos son síntomas. `continue` suele ser un filtro sin nombre; `break`, una búsqueda o un "toma mientras" sin nombre.

Ejemplo:

```python
for p in pedidos:
    if p.cancelado:
        continue
    if p.total > 1000:
        encontrado = p
        break
```

Para entenderlo hay que simularlo: seguir saltos, recordar el estado y preguntarse qué vale `encontrado` si no aparece nada. Ahora, con nombre:

```python
activos = (p for p in pedidos if not p.cancelado)
encontrado = next((p for p in activos if p.total > 1000), None)
```

O mejor, `primer_pedido_grande(pedidos)`. Se lee qué se busca, no cómo se recorre, y el caso "no hay ninguno" queda a la vista.

Quien cambia el `break` por una bandera booleana no arregla nada: conserva la operación anónima y le añade una variable. Quien defiende el `break` por claro defiende la claridad de un mecanismo, no de una intención.

Concedo algo: si el cuerpo mezcla efectos, reintentos y varias salidas, el nombre no siempre aparece a la primera. Pero eso suele indicar que hay varias operaciones revueltas, no que falte un salto.

Mi pregunta, antes de discutir la salida: ¿cómo se llama lo que hace este bucle?

---

## Moderador

**Dónde chocan:** Chocan en dónde debe quedar escrito por qué termina un bucle: en su condición, para poder afirmarlo al salir; en el punto exacto donde se decide, para no cargar con más estado; o en el nombre de una operación, para no tener que leer el bucle.

---

## El lector cansado (Vibe): réplica 1

> **Le preguntan:** Lector cansado, tu ejemplo tiene un solo break y una lista de usuarios, el caso más amable posible. Pon ahora el mismo bucle tres años después, con cuatro break y dos continue repartidos en ochenta líneas: al llegar a la línea siguiente al bucle, ¿qué sabes seguro y cuántas salidas has tenido que retener para saberlo? Si la respuesta es «depende», di en qué punto exacto tu regla de retener menos cosas pasa a prohibir el break.

A la línea siguiente sé sólo que el bucle terminó; no qué rama lo terminó. Para saberlo habría que retener cuatro salidas; los dos `continue` son desvíos, no salidas. La respuesta es «depende». Ahí cedo exactamente: mi regla deja de bastar, y prohíbe `break`, cuando para entender la línea siguiente hay que recordar cuál de varias salidas se tomó.

Al demostrador estricto le respondo con este caso:

```
mientras i < n:
    si lista[i] = x entonces break
    i := i + 1
```

Al salir, `i = n` significa «no apareció» y `i < n` significa «apareció en `lista[i]`». La condición no lo afirma, pero el valor de `i` sí lo distingue y la promesa posterior se comprueba sin bandera. Exigir que toda garantía quede escrita en la condición confunde verificar con dejarla redundante.

---

## El demostrador estricto (OpenCode): réplica 1

> **Le preguntan:** Demostrador estricto, dices que con break caben dos historias al salir, pero tu condición también deja dos: «i = n o encontrado», y tienes que consultar la bandera para distinguirlas. En la versión con break basta mirar si i < n: ¿qué garantía concreta pierdes ahí, aparte de que no esté escrita en la cabecera? Y si el bucle tiene cinco motivos para parar, ¿sigues defendiendo cinco banderas aunque quien lo mantenga se equivoque al actualizarlas, o ese precio tampoco es asunto tuyo?

Perdida concreta: mi postcondición sale de la cabecera y vale para cualquier cuerpo que respete la condición; en tu versión, «si i<n entonces hallado» es invariante del cuerpo. Añade un segundo break (error, tiempo agotado): la cabecera no cambia, la postcondición sí. Eso pierdo: la cabecera deja de ser contrato y pasa a ser comentario que hay que comprobar contra el cuerpo. Que baste mirar i<n es cierto, pero esa implicación la sostiene el cuerpo, no la condición.

Cinco motivos: no defiendo cinco banderas. Defiendo un solo valor en la cabecera —`mientras motivo = buscando`—, que puede nombrar cinco estados. Cedo eso: la condición puede ser un estado enumerado, no solo una comparación. No cedo que el estado viva fuera.

Ataque a El lector cansado: en un `mientras` con avance manual, `continue` salta la actualización. Su «el destino es el siguiente giro» es falso: el destino es la cabecera, e `i` no avanzó. Bucle infinito, o parada que la cabecera no cuenta.

---

## El enemigo del bucle (Claude): réplica 1

> **Le preguntan:** Enemigo del bucle, tu next(...) también se detiene al primer hallazgo: alguien escribió esa parada por debajo, y a esa persona no le has dicho nada. Si te toca escribir primer_pedido_grande en C, sin generadores ni biblioteca que te salve, ¿pones break, pones bandera o qué pones? Y en el bucle con efectos y reintentos que tú mismo concedes, responde sin volver a decir que hay que partirlo: ¿cómo se sale de él?

En C no pongo ni `break` ni bandera: pongo `return`.

```c
const Pedido *primer_pedido_grande(const Pedido *p, size_t n) {
    for (size_t i = 0; i < n; i++)
        if (!p[i].cancelado && p[i].total > 1000)
            return &p[i];
    return NULL;
}
```

Cedo esto: ese `return` es una salida anticipada, pariente directa del `break`. Mi marco no elimina el salto; le da un nombre y un resultado. Quien lo escribe por debajo necesita saltar.

¿Y el bucle con efectos y reintentos? Se sale con `break` o `return` en cuanto hay éxito o error definitivo. Ahí cedo también: el salto es legítimo, y mi «síntoma» era demasiado general.

Ataco al demostrador. Su garantía depende de que toda causa de salida quepa en la condición. Caso: leer de un socket hasta fin de datos, error o mensaje completo. Su condición exige tres banderas, y al salir solo afirma que alguna se activó; aún hay que preguntar cuál. Además, tras un error de lectura debe proteger el resto del cuerpo para no procesar basura. Con `return ERROR`, `return FIN` y `return mensaje`, cada salida afirma exactamente qué pasó. La garantía no se pierde: pasa de la condición al contrato de la función, que es lo que lee quien llama.

---

## Moderador

**Dónde chocan:** Ya nadie niega que haya que saber por qué terminó el bucle; chocan en quién responde de ello cuando el código cambia: una cabecera con el motivo escrito, el cuerpo que salta y hay que releer, o una función cuyo contrato promete cada resultado.

---

## Manuel

Introduzcamos el concepto de complejidad ciclomática en el análisis

---

## El lector cansado (Vibe): réplica 2

> **Le preguntan:** Lector cansado, tu nueva regla prohíbe el break según lo que necesite la línea siguiente, así que un bucle correcto hoy pasa a estar prohibido mañana sin que nadie lo toque, solo porque alguien añadió código debajo. ¿Quién se da cuenta de eso, y cuándo? Y sigue sin respuesta el continue que se salta el «i := i + 1» en un mientras: ¿lo prohíbes ahí, o aceptas que tu «destino fijo» obliga a leer el cuerpo entero?

Nadie lo detecta solo: lo ve quien lee el código de abajo; el bucle no avisa cuando ese código cambia. Cedo que mi regla no puede prohibir `break`; sólo señaliza lectura. Sí prohíbo `continue` cuando salta el único `i := i + 1`, porque puede no haber próximo giro; cedo que «destino fijo» no evita leer el cuerpo.

A quien decide: la ciclomática cuenta caminos —decisiones + 1—, no estados que retengo ni quién actualiza el contrato. Sirve de alarma, no de regla.

Ataco al enemigo del bucle: si el socket da error a mitad de un mensaje, `return ERROR` afirma el error pero pierde los bytes parciales. Para conservarlos, el contrato debe devolver también eso; la garantía no viaja sola con el `return`.

---

## El demostrador estricto (OpenCode): réplica 2

> **Le preguntan:** Demostrador estricto, con «mientras motivo = buscando» la cabecera solo te asegura que motivo ya no vale «buscando»; que «hallado» signifique de verdad hallado lo sostiene cada asignación del cuerpo, justo lo que reprochabas al break. ¿En qué es entonces más contrato tu cabecera que la suya? Y en el socket, cuando falla la lectura a mitad del cuerpo, ¿cómo evitas procesar basura: envolviendo todo lo que queda en condicionales, o saltando?

En eso tiene razón y cedo: con `motivo` enumerado, la cabecera solo garantiza `motivo ≠ buscando`; que «hallado» sea verdad lo sostienen las asignaciones del cuerpo, igual que en su break. Mi forma no es más contrato ahí: es un solo punto de salida donde colgar el invariante, no cinco. Cedo que llamé contrato a lo que solo es localización.

Socket: sí, envuelvo cada paso en `si no error`, y a mitad de cuerpo eso son tantos guardas como pasos. El salto es más barato y no lo niego; lo excluyo por regla.

Complejidad ciclomática: no me da la razón. Mis guardas también son decisiones; puedo salir peor que el break. Mide caminos, no dónde vive la garantía de salida.

Ataque a El enemigo: su `return` promete el resultado, pero con un recurso abierto antes del bucle la promesa no cubre su liberación. Cada `return` es otra obligación de cerrar; el contrato de la función no menciona el lock, y un `return` nuevo sin cerrar no lo delata. En C no hay `defer`; ahí el salto reparte la limpieza.

---

## El enemigo del bucle (Claude): réplica 2

> **Le preguntan:** Enemigo del bucle, empezaste diciendo que el error era abrir el bucle y has acabado escribiendo uno con salto dentro y aceptando break en los reintentos: ¿qué prohíbe hoy tu postura que no permita ya el lector cansado? Además, tu contrato «return mensaje» no lo comprueba nadie al leer la firma. Si uno de esos return sale sin liberar memoria o sin cerrar el socket, ¿en qué parte del nombre de la función se ve?

Prohíbe una cosa: dejar en medio de una función mayor un bucle que solo busca, filtra o acumula. El lector cansado lo admite si se lee bien; yo exijo extraerlo o usar la operación existente. En reintentos con efectos ya no prohíbo nada que él permita.

¿La fuga de memoria o el socket abierto? No se ven en ninguna parte del nombre. Cedo: el contrato promete resultados, no limpieza. Eso lo cubren `with`, `defer` o, en C, una salida común de limpieza.

A quien decide: la ciclomática sirve, pero no arbitra esto. Cuenta decisiones, no saltos: el `if` suma, el `break` no. Contando condiciones, la búsqueda con `break` da 3 y con bandera, 4. Tampoco me corona: extraer una función reparte la complejidad, no la borra. La **complejidad esencial**, también de McCabe, sí penaliza los saltos que rompen la estructura, aunque no dice si el código se entiende.

Al demostrador: reprochaba al `break` que, al añadir otra causa, la cabecera no cambia y la postcondición sí. A `mientras motivo = buscando` le pasa igual: añade `tiempo_agotado` y la cabecera queda idéntica. Al salir solo afirma `motivo ≠ buscando`; que `hallado` implique `lista[i] = x` lo sostiene el cuerpo. Su contrato también hay que releerlo.

---

## Manuel

Introduce el ruido que generan en las pruebas

---

## Moderador, cierre

**1. Qué cedió cada uno**
- **El lector cansado:** su regla no puede prohibir `break`, solo avisar. «Destino fijo» no evita leer el cuerpo, y rechaza el `continue` que se salta el único avance.
- **El demostrador estricto:** su cabecera no es más contrato que el `break`, solo un punto único de salida. Admite que el salto sale más barato en el socket y que lo excluye por regla.
- **El enemigo del bucle:** el salto es legítimo en reintentos, y el nombre de una función no revela si limpia sus recursos.

**2. Qué quedó sin contestar**
- El ruido en las pruebas, que usted pidió introducir. Hablaron de complejidad ciclomática, pero nadie dijo qué forma exige más casos, deja más ramas sin cubrir o produce fallos más difíciles de localizar.
- Cómo conservar los bytes parciales cuando `return ERROR` corta un mensaje.
- Quién detecta que un cambio posterior ha roto lo que se suponía al salir.

**3. Qué supuesto compartieron todos**
Que la garantía se obtiene leyendo el código: la cabecera, el cuerpo o el nombre. Nadie planteó que pudieran sostenerla las pruebas o las herramientas.

**4. La decisión que le toca**
Cuando un bucle pueda terminar por varios motivos, ¿qué coste prefiere que asuma su equipo, también al probarlo: releer el cuerpo, mantener estado y guardas, o extraer funciones y vigilar su limpieza?
