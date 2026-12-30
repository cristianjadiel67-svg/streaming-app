# StreamVault

Aplicación SwiftUI para iOS 17+ con arquitectura MVVM, catálogo de anime de AniList y catálogo de películas/series de TMDB, reproductor AVPlayer y una interfaz móvil con materiales translúcidos estilo Liquid Glass.

## Abrir y ejecutar

Abre `StreamVault.xcodeproj` con Xcode, selecciona un simulador o dispositivo iOS 17+, y ejecuta el esquema `StreamVault`. AniList funciona sin credenciales. Para incluir películas, series y anime adicional de TMDB, añade tu clave API en **Repositorios → Catálogo TMDB** y selecciona español de México o España. La clave se guarda localmente en `UserDefaults`; no se incluye una clave compartida dentro de la aplicación.

## Descargar el IPA

El workflow **Compilar IPA sin firmar** genera un archivo llamado `StreamVault.ipa` dentro del artefacto `StreamVault-ipa`. GitHub Actions entrega sus artefactos descargados como ZIP; extrae ese ZIP y selecciona únicamente `StreamVault.ipa` en tu instalador. No selecciones el ZIP del artefacto ni la carpeta `Payload`. El IPA no está firmado; la instalación depende de un método compatible con apps sin firma. Para usar Sign in with Apple en una compilación firmada, el equipo de Apple Developer debe habilitar esa capacidad para el identificador de la app.

## Repositorios

AniList y TMDB solo proporcionan catálogo y metadatos: no alojan ni entregan video. Para reproducir, configura una fuente de streams autorizada. Se puede importar un archivo JSON local o registrar una URL HTTPS a un `repo.json`. Cada stream debe apuntar a una URL HTTP/HTTPS con extensión `.m3u8` o `.mp4`. Los IDs del manifiesto se pueden indicar como IDs numéricos de AniList/TMDB; para Stremio, el ID debe ser compatible con el addon que registres. El perfil permite iniciar sesión con Apple o continuar localmente; el progreso y Mi Lista se guardan en el dispositivo. Para sincronización en la nube o Google se necesita configurar un backend/OAuth propio.

```json
{
  "streams": [
    {
      "animeID": "16498",
      "episode": 1,
      "streams": [
        {
          "title": "Servidor 1080p",
          "url": "https://media.example/episode.m3u8",
          "quality": "1080p",
          "language": "es-419",
          "subtitleURL": "https://media.example/subs.vtt"
        }
      ]
    }
  ]
}
```

Para un addon Stremio, introduce la URL base o la URL completa de `manifest.json`; la app valida sus `resources` y no consulta endpoints de streams en addons solo de catálogo. Los addons reciben IDs IMDb resueltos con TMDB o IDs Kitsu/IMDb disponibles desde AniList. Para una serie se consulta `/stream/series/{id}:{temporada}:{episodio}.json`; para una película, `/stream/movie/{id}.json`. El reproductor utiliza los headers `behaviorHints.proxyHeaders.request` cuando el addon los proporciona. El catálogo ofrece metadatos localizados; la disponibilidad de audio latino depende de las fuentes configuradas y sus metadatos. Los streams marcados `es-419`, `es-MX`, `latam` o `latino` aparecen primero.