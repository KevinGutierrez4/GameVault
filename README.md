# GameVault

Aplicación Flutter para catálogo de videojuegos y pedidos simulados.

## Estado del proyecto

- Pantalla inicial adaptable a móvil y web.
- Catálogo con búsqueda y filtros por género.
- Ficha de videojuego y carrito con cantidades y total.
- Flujo de pedido simulado, sin pagos.
- Pantalla de acceso y registro.
- Adaptadores preparados para Firebase Authentication y Cloud Firestore.
- El modo inicial es una demostración local. La autenticación y los pedidos reales en la nube quedan desactivados hasta configurar un proyecto Firebase.

## Ejecutar la demostración

Requisitos: Flutter estable y Dart incluidos con Flutter.

```powershell
flutter pub get
flutter run -d chrome
```

En la ventana de acceso de demostración se puede usar cualquier correo válido y una contraseña de seis caracteres o más. Esa cuenta solo vive en memoria durante la sesión; no representa una autenticación real.

## Activar Firebase

1. Crea un proyecto Firebase para GameVault.
2. Registra una app web o Android y copia `apiKey`, `appId`, `messagingSenderId`, `projectId` y `authDomain` desde la configuración de la app.
3. En Firebase Authentication, habilita el proveedor **Correo electrónico/contraseña**.
4. Crea una base Cloud Firestore en modo producción y publica las reglas de `firestore.rules`.
5. En Firestore crea la colección `games`. Agrega documentos con los IDs `g1` a `g6` y los campos del catálogo que aparecen en `firestore_seed/games.json`.
6. Ejecuta la aplicación con las opciones de Firebase de tu proyecto. Sustituye los valores entre `< >` por los de Firebase:

```powershell
flutter run -d chrome `
  --dart-define=FIREBASE_ENABLED=true `
  --dart-define=FIREBASE_API_KEY=<apiKey> `
  --dart-define=FIREBASE_APP_ID=<appId> `
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=<messagingSenderId> `
  --dart-define=FIREBASE_PROJECT_ID=<projectId> `
  --dart-define=FIREBASE_AUTH_DOMAIN=<projectId>.firebaseapp.com
```

Para Android usa el `appId` de la app Android registrada. No subas credenciales administrativas ni archivos de claves de servicio al repositorio. Los valores de configuración de cliente Firebase identifican la app; las reglas de Firestore limitan el acceso a los datos.

## Datos de Firestore

`games/{gameId}` contiene `title`, `genre`, `platform`, `price`, `rating`, `description`, `color`, `icon` y `badge`.

`orders/{orderId}` lo crea la aplicación al confirmar un pedido. Incluye `userId`, `email`, `items`, `total`, `createdAt` y `status`. Es un pedido de demostración y no procesa pagos.

## Organización propuesta del equipo

- Juan Sebastian Gomez Acebey: interfaz y navegación.
- Kevin Leonel Guierrez Merida: lógica, datos e integración de Firebase.
- Cada integrante debe crear su propia rama, registrar sus cambios y abrir un pull request para revisión. La autoría debe corresponder a la cuenta de quien hizo el trabajo.

Convención sugerida: `feat/catalogo`, `feat/autenticacion` y `feat/pedidos`.

## Estructura

```text
lib/
  main.dart
  models/game.dart
  screens/storefront.dart
  services/auth_service.dart
  services/game_repository.dart
firestore.rules
firestore_seed/games.json
```

## Reparto del trabajo

Las seis partes, responsables, ramas sugeridas, orden y evidencias están en [DISTRIBUCION_TAREAS.md](DISTRIBUCION_TAREAS.md).

