# StreamVault

Aplicación SwiftUI para iOS 17+ con arquitectura MVVM, catálogo de anime de AniList y catálogo de películas/series de TMDB, reproductor AVPlayer y repositorios de streams configurados por el usuario.

## Abrir y ejecutar

Abre `StreamVault.xcodeproj` con Xcode, selecciona un simulador o dispositivo iOS 17+, y ejecuta el esquema `StreamVault`. AniList funciona sin credenciales. Para incluir películas, series y anime adicional de TMDB, añade tu clave API en **Repositorios → Catálogo TMDB**. La clave se guarda localmente en `UserDefaults`; no se incluye una clave compartida dentro de la aplicación.

## Descargar el IPA

El workflow **Compilar IPA sin firmar** genera el artefacto `StreamVault-unsigned-ipa`. Descarga el artefacto de una compilación exitosa y extrae el ZIP que descarga GitHub; dentro encontrarás `StreamVault-unsigned.ipa`, que es el archivo que debes seleccionar en tu instalador. No selecciones el ZIP del artefacto ni la carpeta `Payload`. El IPA no está firmado; la instalación depende de un método compatible con apps sin firma.

## Repositorios

Se puede importar un archivo JSON local o registrar una URL HTTPS a un `repo.json`. Cada stream debe apuntar a una URL HTTP/HTTPS con extensión `.m3u8` o `.mp4`. Los IDs de AniList y TMDB son sus IDs numéricos; al añadir un addon Stremio se puede indicar la temporada que se usará en el endpoint.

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

Para un addon Stremio, selecciona ese formato e introduce la URL base y temporada. La aplicación consulta `/stream/series/{id}:{temporada}:{episodio}.json`. El catálogo ofrece metadatos localizados con `es-MX`; la disponibilidad de audio latino depende de los repositorios configurados y sus metadatos. Los streams marcados `es-419`, `es-MX`, `latam` o `latino` aparecen primero.