# Catálogo y fichas de juegos

El catálogo se consulta mediante `GamingDataService` y el servicio local de GameVault. La interfaz permite buscar por texto y cargar más resultados. La ficha amplía la información disponible para cada título y conserva enlaces a las fuentes cuando el servicio devuelve esos datos.

## Datos y disponibilidad

- Los modelos `Game`, `GamingGame` y `VideoGameDetails` separan los datos de tienda de la información del catálogo externo.
- Las fechas, plataformas, géneros, puntuaciones e imágenes se muestran solo cuando llegan desde la fuente.
- Si el servicio no está disponible, la pantalla presenta un estado de error y permite volver a intentar.
- El conjunto inicial se guarda en `tool/catalog_seed.json` para que el servidor pueda responder sin depender de una API comercial de juegos.
