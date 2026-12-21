# Compilar la app de iOS desde el Mac alquilado

Guía para hacerlo con OpenClaw dentro del Mac, sin copiar y pegar errores.
Todo se ejecuta en la **Terminal del Mac**, en este orden.

**Tiempo estimado:** 3-4 horas la primera vez.
**Coste de Mac:** ~4-6 horas de alquiler (~5-8 USD).

---

## PASO 0 · Antes de conectarte

Ten a mano:
- [ ] El Apple ID de la cuenta de desarrollador (Javier Florez)
- [ ] La contraseña del Mac que te da MacinCloud
- [ ] Buena conexión a internet (10 Mbps o más)

---

## PASO 1 · Descargar el proyecto

En el Mac, abre **Safari** y entra en:

```
https://clubalasdoradas.org/app/airlovers-vuelo-ios.zip
```

Se descarga en `Descargas`. Doble clic para descomprimir.
Queda una carpeta llamada `ios-app`.

---

## PASO 2 · Abrir Terminal

Launchpad → Terminal (o `⌘ + espacio` → escribe "Terminal" → Enter).

---

## PASO 3 · Instalar Homebrew

Copia y pega esta línea entera. Tarda 5-10 minutos.

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

- Pide la **contraseña del Mac** (la de MacinCloud). Al escribir no se ven los caracteres: es normal, escribe y Enter.
- Al terminar, puede pedirte ejecutar dos comandos más. **Cópialos y ejecútalos** (te los muestra en pantalla, empiezan por `echo` y `eval`).

Comprobar que quedó:

```bash
brew --version
```

Debe responder algo como `Homebrew 4.x.x`.

---

## PASO 4 · Instalar XcodeGen

```bash
brew install xcodegen
```

Comprobar:

```bash
xcodegen --version
```

---

## PASO 5 · Generar el proyecto Xcode

```bash
cd ~/Downloads/ios-app
xcodegen generate
```

Debe aparecer `AirloversVuelo.xcodeproj` en la carpeta.
Si sale un error de `project.yml`, cópialo y mándamelo.

---

## PASO 6 · Abrir Xcode y firmar con tu cuenta

```bash
open AirloversVuelo.xcodeproj
```

Dentro de Xcode:

1. Menú **Xcode → Settings…** (o `⌘,`)
2. Pestaña **Accounts**
3. Botón **+** (abajo izquierda) → **Apple ID**
4. Entra con el Apple ID de desarrollador
5. En la lista debe aparecer **Javier Florez — Apple Developer Program**
6. Cierra Settings

Luego, en la ventana principal:

1. Panel izquierdo: toca **AirloversVuelo** (el icono azul, arriba)
2. Pestaña **Signing & Capabilities**
3. **Team** debe decir **Javier Florez (AMQ9G3G282)**
4. Marca **Automatically manage signing**

---

## PASO 7 · Primera compilación

Arriba, en el selector de destino:

```
Any iOS Device (arm64)
```

⚠️ **No** elijas un simulador: el GPS en segundo plano no existe ahí.

Menú **Product → Build** (o `⌘B`).

**Aquí van a salir errores.** Es lo esperado: el código se escribió sin compilador.
Cuando termine, en el panel izquierdo de Xcode hay una lista con las líneas en rojo.

---

## PASO 8 · Sacar los errores en texto

Para mandármelos sin fotos, ejecuta esto en Terminal:

```bash
cd ~/Downloads/ios-app
xcodebuild -project AirloversVuelo.xcodeproj \
  -scheme AirloversVuelo \
  -destination 'generic/platform=iOS' \
  -configuration Release \
  build 2>&1 | tee ~/errores.txt
```

Al terminar, abre el archivo:

```bash
open ~/errores.txt
```

Copia **todo** el contenido y mándamelo. Yo corrijo y te devuelvo los archivos.

---

## PASO 9 · Cuando compile sin errores: Archive

Menú **Product → Archive**.

Tarda 2-5 minutos. Al terminar se abre el **Organizer**.

---

## PASO 10 · Subir a TestFlight

En el Organizer:

1. Selecciona el archive de arriba
2. Botón **Distribute App**
3. **App Store Connect** → **Next**
4. **Upload** → **Next** → **Next** → **Upload**

Tarda 5-15 minutos en procesar. Te llega un correo cuando esté listo.

---

## PASO 11 · Crear la app en App Store Connect

Entra en `https://appstoreconnect.apple.com` con el mismo Apple ID.

**My Apps → + → New App**:

| Campo | Valor |
|---|---|
| Plataformas | iOS |
| Nombre | Airlovers Vuelo |
| Idioma principal | Español (España) |
| Bundle ID | org.airlovers.vuelo |
| SKU | airlovers-vuelo |
| Acceso de usuario | Acceso completo |

---

## PASO 12 · Añadir los pilotos a TestFlight

En App Store Connect → tu app → **TestFlight**:

1. Selecciona el build subido
2. **Manage Compliance** → pregunta por cifrado → responde **No** (solo usa HTTPS)
3. **External Testing → +** → crea un grupo llamado "Pilotos"
4. Añade los correos de los 8 pilotos

Apple revisa la primera build externa: 1-2 días. Después, cada piloto recibe
un correo con un enlace. Tiene que instalar **TestFlight** de la App Store
y abrir el enlace.

---

## Antes de cerrar la sesión del Mac

**Descarga el proyecto corregido** (si hice cambios), o súbelo a GitHub:

```bash
cd ~/Downloads
zip -r ios-app-corregido.zip ios-app
```

Y descarga ese zip a tu computador. El Mac alquilado puede resetearse.

---

## Si algo falla

Mándame:
- El comando que ejecutaste
- El texto del error completo (no una foto)

Con eso lo corrijo.

---

## Nota sobre OpenClaw dentro del Mac

Se puede instalar OpenClaw en el Mac y trabajar desde ahí (Node + npm).
Los pasos serían:

```bash
# Instalar Node
brew install node

# Instalar OpenClaw
npm install -g openclaw
openclaw --version
```

Pero **para esta primera compilación no hace falta**: los comandos de esta guía
se ejecutan igual de bien a mano, y tú me pasas los errores. Con OpenClaw dentro
del Mac yo podría hacerlo solo, pero requiere configurar un canal y la API Key
de App Store Connect. Es la siguiente etapa, no la primera.
