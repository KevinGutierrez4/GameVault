# Estrenos y noticias

El calendario consulta el endpoint `/api/upcoming`; la sección informativa usa `/api/news`. El servidor consolida las fuentes de videojuegos y puede almacenar los resultados en Firestore para reutilizarlos entre sesiones. La app permite filtrar próximos lanzamientos por fecha y plataforma.

Las tarjetas de noticias conservan el título, la imagen disponible, el resumen y el enlace del medio original. Al abrir una noticia se presenta una vista de lectura con el enlace para consultar la publicación completa. Si el medio impide extraer texto, se informa el error y se mantiene el acceso al artículo original.

La fecha de actualización y el origen aparecen en la interfaz para distinguir datos recientes de los que están en caché.
