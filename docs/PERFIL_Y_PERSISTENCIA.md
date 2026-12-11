# Perfil, biblioteca y persistencia

El perfil usa Firebase Authentication para iniciar y cerrar sesión. Firestore guarda la biblioteca y la URL del avatar por usuario; Hive conserva el carrito y una copia local de los datos del perfil y la biblioteca para recuperar el estado sin conexión.

## Avatar y estados

Las imágenes se cargan a Cloudinary con un preset unsigned. La app comprueba que el archivo sea una imagen y que no supere 5 MB, y luego guarda la URL segura en Firestore. Durante la carga se muestra progreso; si la configuración falta o el servicio falla, el perfil muestra un mensaje y permite intentarlo de nuevo.

Para ejecutar el recorrido completo se requieren Firebase Auth, Firestore y las variables `CLOUDINARY_CLOUD_NAME` y `CLOUDINARY_UPLOAD_PRESET`.
