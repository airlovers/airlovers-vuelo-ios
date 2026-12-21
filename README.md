# Airlovers Vuelo — app de iOS

Bitácora de vuelo para el club Alas Doradas. Graba el recorrido del parapente,
detecta despegue y aterrizaje, y sube el vuelo al mismo servidor que la app de
Android.

## Estado del proyecto

**Lee `ESTADO.md`.** Ahí está lo escrito, lo que falta y lo que está bloqueado.

## Lo que hay que hacer para compilar

Hace falta un Mac. No hay forma de saltarlo: el compilador de Swift para iOS
solo existe en macOS.

```bash
# 1. Instalar XcodeGen (una vez)
brew install xcodegen

# 2. Generar el proyecto
cd ios-app
xcodegen generate

# 3. Abrir en Xcode
open AirloversVuelo.xcodeproj
```

En Xcode, antes de compilar:

1. **Rellenar `DEVELOPMENT_TEAM`** en `project.yml` con el Team ID de la cuenta
   de desarrollador, o elegir el equipo en *Signing & Capabilities*.
2. Elegir el iPhone de destino o un simulador.
3. Compilar (⌘R).

## Estructura

```
AirloversVuelo/Sources/
  AirloversApp.swift      Punto de entrada
  VistaPrincipal.swift    La pantalla del piloto
  VistaPerfil.swift       Cédula y nombre
  ServicioUbicacion.swift GPS en segundo plano + orquestación del vuelo
  DetectorVuelo.swift     Despegue y aterrizaje (reglas de diciembre)
  EscritorTrack.swift     Acumula puntos, arma el JSON
  ClienteSitio.swift      Geocercas y configuración, con caché
  Terreno.swift           Altura sobre el terreno
  Avisos.swift            Voz
  Subidor.swift           Sube el vuelo
  Diagnosticador.swift    Partes de diagnóstico
  Servidor.swift          Cliente HTTP (ÚNICO sitio con el dominio)
  Modelos.swift           Datos
  PerfilStore.swift       Persistencia del perfil
AirloversVuelo/Info.plist Permisos de ubicación en segundo plano
project.yml               Descripción del proyecto para XcodeGen
```

## Regla de oro

**El dominio del servidor aparece en UN solo archivo:** `Servidor.swift`.
Si el club cambia de dominio, se toca ahí (o se cambia en la base, que es
incluso mejor: la app lo pregunta al arrancar).

En la app de Android esto está escrito 14 veces. Aquí no se repite ese error.

## Por qué cada regla del detector está comentada

Cada umbral del `DetectorVuelo` lleva la fecha y el fallo de campo que lo
provocó. **No son números arbitrarios:** salieron de vuelos reales que se
partieron, se cerraron en el aire o no se detectaron. Si hay que cambiarlos,
leer primero el comentario.
