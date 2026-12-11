# Modelo, Vista, Controlador

Las virtudes son del diseñador, no del producto: así se mantiene el paralelo con Ultima, donde el virtuoso es el Avatar. Las combinaciones de pares se apoyan en las relaciones que Gamma, Helm, Johnson y Vlissides identifican dentro de MVC (*Design Patterns*, cap. 1): Observer entre Modelo y Vista, Strategy entre Vista y Controlador.

## Principios

- **Modelo**: representar y encapsular los datos y la lógica de negocio, con independencia de la interfaz.
- **Vista**: presentar los datos del Modelo en un formato adecuado para el usuario, sin modificarlos.
- **Controlador**: recibir las acciones del usuario y traducirlas en operaciones sobre el Modelo y la Vista.

## Virtudes

- Del **Modelo** surge la **Abstracción**: capturar el dominio sin pensar en la pantalla.
- De la **Vista** surge la **Claridad**: mostrar lo necesario, de forma que se entienda.
- Del **Controlador** surge la **Mediación**: traducir la intención del usuario en operaciones del sistema.

- **Modelo y Vista**, unidos por Observer, dan la **Coherencia**: la vista nunca muestra un estado que el modelo no tiene.
- **Vista y Controlador**, unidos por Strategy, dan la **Versatilidad**: la forma de responder al usuario se puede cambiar sin tocar la vista.
- **Modelo y Controlador** dan el **Rigor**: toda transición de estado que el controlador provoca es válida para el modelo.

- La ausencia de **Modelo, Vista y Controlador** es la *Improvisación*: todo se resuelve donde cae, mezclando datos, presentación y control. La literatura la conoce como *Smart UI* (Evans) o *Big Ball of Mud* (Foote y Yoder). Su opuesto, la séptima virtud, es la **Previsión**: anticipar que el sistema va a cambiar y diseñar para ello.

- La confluencia de **Modelo, Vista y Controlador** conforma la **Separación de responsabilidades**, octava virtud que contiene a todas las demás.

|Principio|Virtud
|-|-
|Modelo|Abstracción
|Vista|Claridad
|Controlador|Mediación
|Modelo & Vista (Observer)|Coherencia
|Vista & Controlador (Strategy)|Versatilidad
|Modelo & Controlador|Rigor
|Modelo & Vista & Controlador|Separación de responsabilidades
|La ausencia de Modelo, Vista y Controlador es Improvisación, cuyo opuesto apunta a la séptima virtud|Previsión

Un diseñador que cultiva estas virtudes produce sistemas fiables, eficientes, usables y mantenibles; esas son cualidades del producto, consecuencia de las virtudes de quien lo diseña.
