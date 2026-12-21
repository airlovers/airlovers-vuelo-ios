# Airlovers Vuelo · iOS — Guía para el Mac

Este proyecto **no se puede compilar en Linux**. Hace falta un Mac con Xcode.
Sigue estos pasos en orden y no debería haber sorpresas.

---

## Antes de empezar: dos cosas que solo puedes hacer tú

1. **Cuenta de desarrollador de Apple aprobada.**
   Comprueba en https://developer.apple.com/account que aparece "Membership details"
   con tu nombre y el Team ID (10 caracteres, tipo `A1B2C3D4E5`). Guárdalo, hace falta.

2. **Mac con Xcode instalado** (versión 15 o superior).
   Se instala desde la App Store. Son ~10 GB, tarda un rato.

---

## Paso 1 · Traer este proyecto al Mac

Copia la carpeta `ios-app` completa al Mac. Puede ser por:
- AirDrop del zip
- `scp` desde el servidor
- Un pendrive

La carpeta debe quedar con esta forma:

```
ios-app/
  AirloversVuelo/
    Info.plist
    Sources/          (14 archivos .swift)
  project.yml
  README.md
  LEEME_PRIMERO.md
```

---

## Paso 2 · Instalar XcodeGen

XcodeGen construye el archivo `.xcodeproj` desde `project.yml`. Así el proyecto
se puede versionar y revisar; el `.xcodeproj` binario genera conflictos.

Abre **Terminal** y ejecuta:

```bash
# Instalar Homebrew si no lo tienes (tarda 5-10 min)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Instalar XcodeGen
brew install xcodegen
```

---

## Paso 3 · Generar el proyecto

```bash
cd ruta/a/ios-app
xcodegen generate
```

Debe crear `AirloversVuelo.xcodeproj`. Si dice algo de `project.yml` mal formado,
avísame con el texto exacto.

---

## Paso 4 · Abrir en Xcode y firmar

```bash
open AirloversVuelo.xcodeproj
```

Dentro de Xcode:

1. **Xcode → Settings → Accounts → +** e inicia sesión con el Apple ID de la
   cuenta de desarrollador. Sin esto, el Team no aparece y la firma falla.
2. En el panel izquierdo, toca el proyecto **AirloversVuelo** (el icono azul de arriba).
3. Pestaña **Signing & Capabilities**.
4. Marca **Automatically manage signing**.
5. En **Team** debe aparecer ya elegido **Javier Florez (AMQ9G3G282)** — está
   puesto en `project.yml`. Si no aparece, elige tu nombre de la lista.
6. Comprueba que **Bundle Identifier** es `org.airlovers.vuelo`.

**Team ID:** `AMQ9G3G282` (cuenta aprobada el 20/12/2026).

Si Xcode se queja del bundle identifier porque ya existe, cambia a
`org.airlovers.vuelo2` en `project.yml` (campo `PRODUCT_BUNDLE_IDENTIFIER`)
y vuelve a ejecutar `xcodegen generate`.

---

## Paso 5 · Compilar

En la barra superior, elige como destino **Any iOS Device (arm64)** (no un simulador:
el GPS y el segundo plano solo existen en un iPhone real).

Luego: **Product → Archive**.

Si salen errores de compilación, **cópialos tal cual y mándamelos**. Es normal que
haya unos pocos en la primera compilación: el código se escribió sin poder compilarlo.

---

## Paso 6 · Subir a TestFlight

Cuando el Archive termine, se abre el **Organizer**.

1. Selecciona el archive recién creado.
2. Botón **Distribute App**.
3. **App Store Connect** → **Upload**.
4. Siguiente, siguiente, **Upload**.

Tarda entre 5 y 15 minutos en procesar. Te llega un correo cuando esté listo
(o un aviso de que algo falló).

---

## Paso 7 · Crear la app en App Store Connect

Entra en https://appstoreconnect.apple.com con el mismo Apple ID.

**My Apps → + → New App**, y rellena:

| Campo | Valor |
|---|---|
| Plataformas | iOS |
| Nombre | Airlovers Vuelo |
| Idioma principal | Español (España) o Español (México) |
| Bundle ID | org.airlovers.vuelo |
| SKU | airlovers-vuelo |

---

## Paso 8 · Añadir los pilotos a TestFlight

Dentro de tu app: **TestFlight** → selecciona el build → **Manage Compliance**.
Te pregunta si la app usa cifrado: responde **No** (solo usa HTTPS).

Después, **External Testing → +** y crea un grupo. Añade los correos de los pilotos.

**Apple revisa la primera build externa: 1-2 días.** Las siguientes son más rápidas.

Cuando la aprueben, cada piloto recibe un correo con un enlace. Tiene que:

1. Instalar **TestFlight** de la App Store.
2. Abrir el enlace del correo.
3. Tocar **Install**.

---

## Lo que NO se puede hacer desde aquí

- **Compilar.** Hace falta macOS.
- **Firmar.** Hace falta el certificado de Apple.
- **Publicar.** Hace falta la cuenta.

Todo lo demás ya está escrito.

---

## Si algo falla

Mándame:
- El texto del error (captura o copiado)
- En qué paso ocurrió

Con eso lo corrijo aquí y te devuelvo el archivo cambiado.
