# GameVault

GameVault es una guía para descubrir videojuegos, revisar estrenos, leer noticias gaming y conversar con un asistente especializado.

## Fuentes y tecnologías

- **Catálogo:** Qwen 3.5 genera un catálogo inicial de 50 videojuegos reales y publicados. Las fichas se enriquecen con resúmenes e imágenes de Wikipedia cuando están disponibles. El catálogo generado se guarda en `tool/catalog_seed.json` para conservarlo entre reinicios.
- **Estrenos:** GameVault consulta el calendario de GX Corner de Opera y combina los datos con Wikidata y noticias gaming revisadas por Qwen. Al llegar una fecha exacta, el juego deja de mostrarse como próximo y se incorpora a Descubrir automáticamente en la siguiente actualización. El endpoint de Opera que usa el backend es `https://proxy.gxcorner.games/new-content/corners/desktop/calendar/{sectionId}/{country}/{language}`; el identificador se busca dinámicamente en las secciones del sitio. No requiere una API key y se llama desde Node para evitar CORS.
- **Noticias:** Google News RSS agrega notas de videojuegos, estudios, consolas y cultura gaming. GameVault resuelve el enlace al sitio editorial y Qwen resume el artículo cuando el medio permite leerlo; si no, resume el texto disponible en el feed.
- **IA Gamer:** Qwen 3.5 4B, ejecutado localmente mediante Ollama con instrucciones especializadas en juegos.
- **Interfaz:** Flutter para web y Android.

## Funciones principales

- **Mi biblioteca:** guarda juegos con los estados Quiero jugar, Jugando, Completado y En pausa. Los visitantes guardan su biblioteca en Hive; al iniciar sesión, se sincroniza con Firestore en `users/{uid}/library/{gameId}`.
- **Avisos de estrenos:** marca los juegos que salen pronto y presenta un resumen de próximos lanzamientos.
- **Calendario:** permite buscar y filtrar estrenos por plataforma y mes. Las fechas se contrastan con las fuentes disponibles y se evita inventar fechas sin confirmar.
- **Noticias:** filtra notas por tema y conserva un enlace directo al sitio editorial para leer la publicación original.
- **Fichas de juegos:** muestran información ampliada, fuentes disponibles y acceso rápido para guardar el título en la biblioteca.
- **Detalles del juego:** amplía las fichas con desarrolladora, publicadora, plataformas y géneros de Wikidata cuando están disponibles, galería de imágenes de Wikipedia, juegos relacionados del catálogo y acceso a búsqueda de tráiler. Los campos sin fuente quedan vacíos para no inventar datos.
- **IA Gamer:** responde sobre videojuegos con el catálogo y noticias recientes que entrega GameVault; cuando hay enlaces disponibles, aparecen como fuentes consultables.
- **Resumen de noticia:** al abrir una nota, Qwen lee el texto público disponible, crea un resumen y puntos clave, presenta la imagen y autor publicados por el medio y deja un enlace al artículo completo.
- **Perfil:** permite cambiar el nombre público de jugador, subir foto y ver estadísticas de la biblioteca personal.

## Requisitos

- Flutter estable y Node.js 20 o posterior.
- Ollama para la IA local: [instalador oficial de Windows](https://ollama.com/download/windows).

## Preparar Qwen

Con Ollama instalado, abre PowerShell en la raíz del proyecto y ejecuta:

```powershell
.\tool\setup_local_ai.ps1
```

El primer uso de la API pide a Qwen crear el catálogo inicial y lo guarda para las siguientes ejecuciones. No se necesita IGDB, RAWG ni una clave de Steam.

Para elegir Gemini opcionalmente, configura `GAMEVAULT_AI_PROVIDER=gemini` y `GEMINI_API_KEY` en `.env`. Por defecto GameVault utiliza Qwen local.

La región del calendario de Opera se configura en `.env` con `GAMEVAULT_RELEASE_COUNTRY=BO` y `GAMEVAULT_RELEASE_LOCALE=es`. El endpoint de GX Corner no tiene documentación pública de API y puede cambiar sin aviso; GameVault conserva Wikidata y noticias como fuentes de respaldo.

## Ejecutar

Para Windows, arranca los servicios de Qwen, la API y el sitio web con:

```powershell
.\tool\start_gamevault.ps1
```

El script deja los tres servicios ejecutándose en segundo plano y abre el sitio en `http://localhost:8092`.

Si prefieres hacerlo manualmente:

```powershell
flutter pub get
node --env-file=.env tool/gamevault_api.mjs
```

En otra terminal:

```powershell
flutter run -d chrome
```

La API escucha en `http://localhost:8787` y Ollama en `http://127.0.0.1:11434`. Los servicios de noticias y enciclopedia requieren conexión a Internet. La disponibilidad de fechas de estreno depende de que los medios publiquen una fecha completa; GameVault no inventa fechas.

## Firebase, base de datos local y Cloudinary

La app ya incluye el flujo de Firebase Authentication con correo y contraseña, Firestore para el catálogo de respaldo, el calendario de estrenos, la biblioteca personal, pedidos y perfil, y Hive CE como base de datos local para persistir carrito, biblioteca de invitado y la última URL de la foto de cada usuario. El calendario completo se guarda en `releaseCalendar` (un documento por juego y `_metadata` para fecha/fuente). La app lo muestra desde Firestore y solo consulta de nuevo las fuentes externas si no hay copia o si tiene más de 6 horas. El botón de actualizar fuerza una sincronización. Si Firestore no está configurado, Estrenos sigue cargando desde la API.

### Configurar Firebase

1. El proyecto Firebase `gamevault-c6808` ya tiene una app web llamada `GameVault Web` y una base **Cloud Firestore** Standard en `southamerica-west1` (Santiago).
2. En **Authentication → Sign-in method** está habilitado **Correo electrónico/Contraseña**.
3. Las reglas del archivo `firestore.rules` están publicadas en Firebase Console → Firestore → Reglas. La biblioteca privada solo puede leerla y modificarla el usuario autenticado propietario; el calendario es legible para todos y solo los usuarios autenticados pueden sincronizarlo.
4. Inicia la app web normalmente; Firebase está habilitado por defecto y su configuración pública está en `lib/firebase_options.dart`:

```powershell
flutter run -d chrome
```

Si necesitas volver al modo de demostración, inicia con `--dart-define=FIREBASE_ENABLED=false`. La app Android aún requiere registrar su app nativa y su configuración correspondiente.

La primera carga o una sincronización manual guarda la cartelera completa en Firestore cuando hay una sesión iniciada. Las lecturas son públicas para que la cartelera cargue también antes de iniciar sesión. La app podrá leer y escribir según lo definido en `firestore.rules`.

### Configurar subida de imágenes

En Cloudinary crea un **unsigned upload preset** limitado a imágenes. No pongas el API secret en Flutter ni en el repositorio. Ejecuta la app agregando el cloud name y el nombre público del preset:

```powershell
--dart-define=CLOUDINARY_CLOUD_NAME=TU_CLOUD_NAME `
--dart-define=CLOUDINARY_UPLOAD_PRESET=TU_PRESET_UNSIGNED
```

En la pantalla **Cuenta**, el usuario autenticado puede subir una imagen de hasta 5 MB. Cloudinary devuelve la URL segura; GameVault la guarda en `users/{uid}` de Firestore y en almacenamiento local para volver a mostrarla. La app muestra un indicador durante la subida y mensajes de validación/error.

### Recorrido funcional para demostrar

1. Registra un usuario o inicia sesión con Firebase Authentication.
2. Agrega un juego al carrito, recarga la app y comprueba que sigue guardado localmente.
3. Confirma el pedido de demostración y revisa el documento en Firestore → `orders`.
4. En **Cuenta**, sube una foto y verifica su URL en Firestore → `users/{uid}` y el archivo en Cloudinary.
5. Agrega un juego a Mi biblioteca y cambia su estado. Con sesión iniciada, verifica el documento bajo `users/{uid}/library`; como invitado, comprueba que persiste tras recargar.
6. Navega entre Descubrir, Estrenos, Noticias, IA Gamer y Cuenta; los estados de carga y errores se muestran en las operaciones de red.

No se requiere ni se configura OpenStreetMap.
