# Distribución del MVP GameVault

Proyecto base: rama `feat/flutter-mvp` del repositorio GameVault.

Integrantes según el README del proyecto:

- **Juan Sebastian Gomez Acebey (Gómez)**: interfaz y navegación.
- **Kevin Leonel Gutierrez Merida (Gutiérrez)**: lógica, datos e integración con Firebase.

## Seis partes de trabajo

| N.º | Responsable | Parte | Alcance y entrega |
|---|---|---|---|
| 1 | Gómez | Estructura visual y navegación | Mejorar la pantalla principal adaptable a móvil y web; ordenar navegación y separar componentes reutilizables. Entrega: flujo entre secciones claro y consistente. |
| 2 | Gómez | Catálogo y ficha de juego | Diseñar tarjetas, búsqueda, filtros por género y detalle del juego; mostrar bien título, plataforma, precio, valoración e información. Entrega: explorar catálogo y abrir una ficha. |
| 3 | Gómez | Carrito y recorrido de compra | Mejorar vista del carrito, cantidades, subtotal/total, estados vacíos y confirmación del pedido simulado. Entrega: recorrido de usuario desde elegir un juego hasta ver confirmación; sin pagos reales. |
| 4 | Gutiérrez | Modelo y catálogo de datos | Mantener el modelo de juego y el repositorio; conectar lectura del catálogo con Cloud Firestore y conservar el modo de demostración local. Entrega: catálogo cargado desde la fuente configurada o fallback documentado. |
| 5 | Gutiérrez | Autenticación y cuenta | Completar registro, inicio/cierre de sesión y estados de sesión con Firebase Authentication; mantener el acceso de demostración cuando Firebase no esté configurado. Entrega: flujo de cuenta verificable. |
| 6 | Gutiérrez | Pedidos y seguridad de Firestore | Guardar pedidos simulados asociados al usuario, definir/probar reglas para juegos y pedidos, y documentar configuración. Entrega: pedido visible en Firestore con reglas publicables; sin integrar pagos. |

## Coordinación y ramas

- Base de integración: `copia-mvp`.
- Rama de trabajo de Gómez: `trabajo/gomez`.
- Rama de trabajo de Gutiérrez: `trabajo/gutierrez`.
- Antes de implementar en paralelo, acuerden el contrato de `Game` y `GameRepository` para que catálogo y fichas consuman los mismos datos.
- Gómez concentra cambios de presentación en `lib/main.dart` y `lib/screens/`; Gutiérrez concentra cambios de lógica en `lib/models/`, `lib/services/`, `firestore.rules` y `firestore_seed/`.
- Si hay que cambiar un archivo compartido, háganlo en un PR pequeño y coordinen primero para evitar conflictos.
- Cada integrante debe usar su propia cuenta para sus commits, trabajar en su rama y abrir un pull request hacia `copia-mvp`. Revisen y fusionen cada PR antes de continuar con una tarea que dependa de ella.

## Orden recomendado

1. Gutiérrez define el contrato de datos (parte 4).
2. Gómez construye navegación y catálogo (partes 1 y 2).
3. Gutiérrez completa autenticación (parte 5).
4. Gómez completa carrito y confirmación simulada (parte 3).
5. Gutiérrez conecta y asegura el guardado de pedidos (parte 6).
6. Ambos hacen una revisión final del recorrido completo y actualizan el tablero del equipo.

## Evidencia para el informe

- Capturas del catálogo, ficha, cuenta y confirmación de pedido.
- Enlaces a los seis issues/tareas del tablero, las ramas y los pull requests.
- Historial de commits de cada integrante con su autoría real.
- Captura de Firestore Authentication y de los documentos guardados, ocultando cualquier dato privado.
