# Estado del proyecto iOS — Airlovers Vuelo

Última actualización: 2026-12-21

## Decisiones tomadas por Javi (16/12/2026)
- **Sin modo prueba.** Ya cumplió su función en Android; la app de iOS nace sin él.
- **Voz:** no tiene que ser colombiana. Se usa la voz del sistema en español (es-ES
  o es-MX, la mejor disponible), más natural y sin coste.
- **Sin mapa en la v1.** Solo los datos y la bitácora. El mapa queda para la v2.
- **El piloto VE su pasajero y los servicios.** Obligatorio.
- **8 pilotos con iPhone:** Stiven, Esteban, Numael, Nicolás, Manuel, Nelson,
  Johan Alejandro. Javi tiene ambos.

## Alcance de la v1 (mínima pero real)
1. Perfil del piloto (cédula + nombre), guardado en el teléfono.
2. Descarga de geocercas y configuración del sitio desde el servidor.
3. GPS en segundo plano con bitácora activa (Core Location).
4. Detección de despegue y aterrizaje con los MISMOS umbrales del servidor.
5. Grabación del track con altitud y AGL.
6. Subida del vuelo al mismo endpoint `/api/vuelo`.
7. Pasajero asignado y servicios en pantalla, refrescados cada minuto.
8. Avisos por voz: inicio de vuelo, aterrizaje, cambio de pasajero.
9. Diagnóstico básico al servidor (`/api/diagnostico`).

## Lo que NO lleva la v1
- Mapa
- Panel de ajustes avanzados
- Modo prueba
- Historial de vuelos en el teléfono

## Bloqueado esperando a Javi
- [ ] Cuenta de desarrollador Apple (99 USD/año)
- [ ] Alquiler de Mac en la nube (3 días, ~20 USD) para compilar y firmar
- [ ] Prueba en un iPhone real

## Escrito (1.959 líneas de Swift)

| Archivo | Líneas | Qué hace |
|---|---|---|
| Servidor.swift | 141 | Cliente HTTP. ÚNICO sitio con el dominio. |
| Modelos.swift | 198 | Geocercas, configuración, pasajero, perfil, puntos. |
| DetectorVuelo.swift | 361 | Las reglas de diciembre, con su historial. |
| EscritorTrack.swift | 118 | Acumula puntos y arma el JSON. |
| PerfilStore.swift | 32 | Cédula y nombre en el teléfono. |
| ClienteSitio.swift | 113 | Geocercas y configuración con caché. |
| Terreno.swift | 77 | AGL desde `/api/terreno`, con caché por celda. |
| Avisos.swift | 147 | Voz con AVSpeechSynthesizer (es-ES). |
| ServicioUbicacion.swift | 314 | GPS en segundo plano + orquestación del vuelo. |
| Subidor.swift | 43 | Sube el vuelo con reintentos. |
| Diagnosticador.swift | 91 | Partes de diagnóstico al servidor. |
| VistaPrincipal.swift | 229 | Pantalla del piloto (SwiftUI). |
| VistaPerfil.swift | 66 | Cédula y nombre. |
| AirloversApp.swift | 29 | Punto de entrada. |

## Falta para poder compilar en el Mac
- [ ] `Info.plist` con los permisos de ubicación en segundo plano
- [ ] `.xcodeproj` (se genera en el Mac con Xcode, o con XcodeGen)
- [ ] `project.yml` para XcodeGen (así el proyecto se regenera sin tocar Xcode)
- [ ] Iconos y pantalla de lanzamiento

## Registro de avances
- 2026-12-16 22:xx · Arrancado el proyecto. Cuatro archivos escritos (≈1.500 líneas
  con comentarios). Servidor.swift centraliza el dominio para poder cambiar
  airlovers.org por el del club sin tocar 14 archivos como en Android.
- 2026-12-16 · DetectorVuelo con las reglas de diciembre: dos caminos de despegue,
  cierre con AGL obligatorio y rumbo 50-180 sostenido 15 s.

## Escrito (completado el 17/12/2026)
- [x] Servicio de ubicación en segundo plano (Core Location)
- [x] Cliente de geocercas y configuración con caché
- [x] Avisos por voz (AVSpeechSynthesizer)
- [x] Subida del vuelo
- [x] Diagnóstico
- [x] Pantalla principal (SwiftUI)
- [x] Pantalla de perfil
- [x] Info.plist con permisos de ubicación
- [x] project.yml para XcodeGen

## Actualización 18/12/2026
- Dominio cambiado a `https://clubalasdoradas.org` en `Servidor.swift`.
- DNS del club verificado, SSL emitido, API respondiendo en el dominio nuevo.

## Correcciones de la revisión del 18/12/2026
Tres fallos encontrados leyendo el código, que habrían roto la app en campo:

1. **Velocidad vertical.** Se pasaba `loc.verticalAccuracy` (el ERROR en
   metros) como velocidad vertical. Con un error de 5 m, el detector creía que
   el piloto subía a 5 m/s. Ahora se calcula con la altura de esta lectura y la
   anterior; si el hueco es >30 s, se deja 0 en vez de inventar.

2. **La voz se pisaba.** `hablando = false` se ponía justo después de
   `speak()`, así que la cola avanzaba mientras la frase seguía sonando. Ahora
   se usa `AVSpeechSynthesizerDelegate`: la cola avanza cuando la frase
   termina de verdad.

3. **Aviso de pasajero fuera del hilo principal.** Se movió dentro de
   `MainActor.run`, y solo se anuncia si el vuelo sigue en curso (una respuesta
   tardía anunciaba un cambio que ya no existía).

Añadido además el **cierre automático por duración**: 6 h de bitácora sin
vuelo, o 3 h de vuelo abierto. Sin esto, un piloto que olvida apagar deja el
teléfono grabando hasta la noche.

## Arreglos del 19/12/2026 (portados de Android)
1. **Filtro de rumbo del despegue.** Ya no exige rumbo 50-180 sostenido 15 s:
   la velocidad sí se sostiene 15 s, el rumbo solo tiene que aparecer una vez.
   El filtro anterior dejaba de detectar despegues reales que giran al salir.
2. **Pasajero al aterrizar.** `pasajeroActual = nil` al cerrar el vuelo: ese
   cliente ya voló y el siguiente vuelo no debe heredarlo.
3. **Verificación de dominio.** `Servidor.verificar()` antes de sincronizar y
   antes de subir. Si el dominio guardado no responde, se pasa al de por
   defecto. Y se guarda la dirección que devuelve el servidor en
   `/api/configuracion` (campo `servidor`).

## Cuenta de Apple — APROBADA (20/12/2026)
- **Team ID: `AMQ9G3G282`** · Individual · renueva el 20/12/2027 · 99 USD/año
- Ya está puesto en `project.yml` (campo `DEVELOPMENT_TEAM`).
- Bundle ID: `org.airlovers.vuelo`


## Arreglos del 21/12/2026 (aprendidos en campo con Android el 20/12)
1. **Transmisor de presencia.** La app NO mandaba nada al servidor hasta
   terminar el vuelo: el máster no la veía en el mapa, el asignador la creía
   ausente y el restaurante no sabía que el piloto estaba esperando. Nuevo
   archivo `TransmisorPresencia.swift`, conectado en `ServicioUbicacion`:
   una señal cada 5 s a `/vuelos/api/vivo`, mismo endpoint y mismo cuerpo que
   Android (`TransmisorVivo.kt`), con uid `presencia_<cedula>`.
   **Un solo filtro de tiempo**, dentro del transmisor.
2. **`veniaDelSuelo`.** El detector abría vuelo aterrizando si se pasaba por
   una geocerca de despegue con velocidad alta: el 20/12 en Android se abrió
   un vuelo fantasma de 20 puntos cruzando el intermedio a 18 km/h. Ahora el
   camino A exige que el piloto viniera lento antes de la racha.

## Escrito (21/12/2026)
| Archivo | Líneas | Qué hace |
|---|---|---|
| TransmisorPresencia.swift | ~110 | Señal en tierra cada 5 s al servidor |

**Total: 15 archivos, ~2.100 líneas de Swift.**

## Siguiente paso
1. Alquilar un Mac por horas (~3 días, ~20 USD).
2. `brew install xcodegen` → `xcodegen generate` → abrir en Xcode.
3. Iniciar sesión con el Apple ID en Xcode → Settings → Accounts.
4. Archive → Distribute → App Store Connect.
5. Crear la app en App Store Connect y añadir los 8 pilotos a TestFlight.

## Pendiente
- [ ] Iconos de la app (se generan en el Mac)
- [ ] Compilar en un Mac y corregir los errores del compilador
- [ ] Probar en un iPhone real
