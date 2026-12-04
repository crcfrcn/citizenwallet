<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Idioma"> <strong>Español</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español ✓</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch</a><br>
<a href="../it/README.md" lang="it" hreflang="it">Italiano</a><br>
<a href="../pt/README.md" lang="pt" hreflang="pt">Português</a><br>
<a href="../ru/README.md" lang="ru" hreflang="ru">Русский</a><br>
<a href="../ar/README.md" lang="ar" hreflang="ar">العربية</a><br>
<a href="../hi/README.md" lang="hi" hreflang="hi">हिन्दी</a><br>
<a href="../ja/README.md" lang="ja" hreflang="ja">日本語</a><br>
<a href="../ko/README.md" lang="ko" hreflang="ko">한국어</a><br>
<a href="../id/README.md" lang="id" hreflang="id">Bahasa Indonesia</a><br>
<a href="../vi/README.md" lang="vi" hreflang="vi">Tiếng Việt</a><br>
<a href="../th/README.md" lang="th" hreflang="th">ไทย</a><br>
<a href="../tr/README.md" lang="tr" hreflang="tr">Türkçe</a><br>
</p>
</details>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="Logotipo CitizenWallet"></p>

# Billetera Ciudadana · CitizenWallet

**Es tu propia billetera y tú mismo tomas la decisión. Primero lee claramente lo que quieres firmar y luego confírmalo en persona.**

CitizenWallet es un producto de firma de códigos QR y administración de cuentas fuera de línea para iOS y Android. Guarda cuentas en dispositivos independientes, revisa solicitudes de CitizenApp, nodos u otros productos compatibles y devuelve resultados firmados respondiendo a códigos QR.

[empezar](#start) · [Escanea el código QR para firmar](#signing) · [Revisa el límite](#review) · [Desarrollo y construcción](#build) · [Navegación del código fuente](#source)

![Ilustración de experiencia de producto para gestión, revisión y confirmación de monederos offline](../../../../icons/story.gif)

## División del trabajo por productos

![Los productos conectados generan solicitudes, las firmas CitizenWallet revisan offline, y los productos conectados continúan enviando y consultando](overview.svg)

| Productos | Cosas responsables |
|---|---|
| CitizenApp, nodo o banco de trabajo | Inicie negocios, prepare solicitudes revisables, transmita transacciones y lea resultados en cadena |
| CitizenWallet | Crear y restaurar cuentas, revisar fuera de línea, autorizar firma, presentar código de respuesta |
| Tiempo de ejecución CitizenChain | Verifique firmas, calificaciones comerciales y reglas en cadena para determinar los resultados reales de la ejecución. |

No es necesario que el dispositivo de billetera esté conectado a Internet. La autorización de firma es para solicitudes específicas, y la finalización de la firma y la efectividad de la transacción final se confirman por separado.

<a id="start"></a>

## empezar

### Obtener software

Consulta los datos de entrega y verificación de la plataforma correspondiente en la página oficial de lanzamiento [Página oficial de lanzamiento](https://github.com/crcfrcn/citizenwallet/releases), o utiliza los canales de tienda que se han abierto en el sitio web oficial. El APK de Android se utiliza para la instalación, AAB se utiliza para la distribución en la tienda; iOS se instala a través de la tienda correspondiente o del canal de prueba autorizado, y IPA requiere calificaciones coincidentes de firma y distribución.

### Prepara tu propia cuenta

1. Cree una nueva billetera o impórtela con su propia frase mnemotécnica y la información de recuperación necesaria.
2. Siga las indicaciones para completar la confirmación de la copia de seguridad y conserve la frase mnemotécnica y los datos de recuperación correspondientes.
3. Administre cuentas de derivados en la misma billetera, vea el tipo de cuenta y la dirección; El nombre de la billetera y el nombre de la cuenta pueden tener hasta 10 caracteres.
4. Presente el código QR de la cuenta o la dirección pública al producto conectado. La clave privada y la frase mnemotécnica permanecen en su propio dispositivo de firma y en su copia de seguridad.

Los diferentes métodos de firma derivan cuentas según sus propias reglas; Las reglas de etapa utilizadas en las transacciones nativas están determinadas por la cadena de destino. Las actualizaciones de software o los cambios de etapa no convertirán cuentas ni migrarán saldos automáticamente.

<a id="signing"></a>

## Complete un escaneo y firme

![El proceso de preparar cuentas, asegurar copias de seguridad, escanear solicitudes, revisar elementos y presentar códigos de respuesta](workflow.svg)

1. Seleccione la cuenta comercial y de firma en el producto en línea y genere un código de solicitud de firma.
2. Utilice CitizenWallet para escanear la solicitud y verificar la cuenta actual y el significado comercial real.
3. Verifique los campos relevantes como beneficiario, monto, identidad de la cadena, institución, CID u objeto de gobierno.
4. Confirmar la firma mediante autorización del dispositivo y presentar el código QR de respuesta de la firma; Las solicitudes que no sean aprobadas se pueden cancelar.
5. El producto en red escanea el código de respuesta y continúa enviándolo, y el resultado final de la ejecución se ve en el producto original.

Se rechazarán solicitudes como caducadas, irreconocibles, conflictos de análisis, inconsistencias de cuentas, hash de creación o cola de firma no válidos y versiones de transacciones no compatibles. Los datos confidenciales sólo se mostrarán cuando se cumplan las condiciones de protección del dispositivo; Las capturas de pantalla, grabaciones de pantalla o fallas de protección afectarán el proceso de visualización y autorización correspondiente.

<a id="review"></a>

## ¿Qué negocios se pueden revisar?

| Categoría | Ya conectado a la escena. |
|---|---|
| Identidad y autorización | Inicio de sesión, confirmación de ciudadanía, primera vinculación, cambios de vinculación admitidos y acceso al trabajo |
| Operaciones de fondos | Transferencias ordinarias, multifirmas personales, fondos institucionales, transferencias entre cadenas y transferencias de activos externos dentro de esta cadena. |
| Intercambio con billetera | Para intercambio directo de pago fijo o depósito fijo, la cuenta receptora debe ser la misma cuenta de firma |
| gobernanza pública | Propuestas registradas, votaciones, legislación, actualizaciones y claves de verificación, etc. |
| Otras autorizaciones | Descifrado de liquidación, confirmación de información de recarga y autorización de liberación e implementación registrada |

La transferencia entre cadenas mueve los activos emitidos originales y el beneficiario puede ser diferente; Exchange en la misma billetera intercambia una moneda en poder de la persona por otra, y la salida se devuelve a la misma cuenta de firma. La billetera revisa el contenido verificado en la solicitud y no crea tareas entre cadenas para productos en red.

El signo verde **indica que la solicitud de registro se ha analizado completamente y que la cuenta y otras verificaciones fuera de línea han pasado. El saldo de**, el fondo común, el precio de mercado, la tasa real, el registro en cadena, la finalidad y la llegada aún deben ser verificados por parte de la red. Cuando los datos sean insuficientes, se mostrarán el hash de creación, el número de activo y la unidad original, y no se inferirá la moneda ni la precisión en función del número.

<a id="build"></a>

## Desarrollar, construir y entregar

La interfaz utiliza Flutter/Dart, y el núcleo de firma lo proporciona la implementación de Rust y el cableado de protocolo compartido de este almacén `signing/`. Se mantiene y publica independientemente de la aplicación de Internet.

La construcción del código fuente requiere el mismo nivel `citizenchain/`, que se utiliza para compartir lenguaje, protocolo de código QR, autenticación de firma y reglas de cadena completas únicas. Para conocer las dependencias y versiones, consulte [pubspec.yaml](../../../../pubspec.yaml), declaración principal de firma [Firmar la declaración principal](../../../../signing/Cargo.toml) y declaración de herramienta [Declaración de herramienta](../../../../scripts/config.mjs).

Las herramientas de declaración actuales incluyen Node.js `25.2.1`, Rust `1.97.1` y Flutter `3.47.2`; Las compilaciones nativas para dispositivos móviles también requieren el SDK/NDK, Xcode y CocoaPods de Android correspondientes. La versión específica y los pasos de entrega oficiales están sujetos al flujo de trabajo [Flujo de trabajo](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Elija una plataforma a la vez. La entrada nativa actual lee el directorio de herramientas nativas declarado, verifica la versión oficial CC58 fija, ensambla la especificación de cadena completa y la biblioteca de firmas Rust, y la construye en un proyecto independiente. Genera `TATA_COMPILE` para firma, instalación y producción, y limpia la ronda actual del sitio temporal una vez finalizado; la persona que llama debe completar la producción del producto antes de que se lance el sitio. La compilación nativa de iOS utiliza aplicaciones sin firmar y la distribución oficial utiliza flujos de trabajo existentes.

Al crear un producto, debe verificar que el núcleo de la firma, las reglas de la cadena, el protocolo del código QR y la interfaz de la billetera se entreguen de la misma manera. La revisión y devolución fuera de línea y la aceptación del equipo de la cadena completa de aislamiento de billetera, terminal de red se realizan por separado.

<a id="source"></a>

## Navegación del código fuente

| camino | Responsabilidades |
|---|---|
| [`lib/`](../../../../lib/) | Página, interacción de cuenta, revisión de escaneo de códigos QR, protección de dispositivos y organización de procesos |
| [`signing/`](../../../../signing/) | Este producto Firma Rust y núcleo de derivación de cuenta. |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Capacidades de dispositivo y entrada de plataforma móvil |
| [`test/`](../../../../test/) | Devolución de contratos de billetera, revisión, protección de dispositivos y construcción |
| [`scripts/`](../../../../scripts/) | Declaración de herramientas, verificación de dependencias fijas y ensamblaje de ingeniería independiente. |
| [`icons/`](../../../../icons/) | El ícono de esta billetera y las instrucciones sobre la experiencia del producto. |

## Documentación y Licencia

[Características detalladas e instrucciones de revisión](../../../../CitizenWallet.md) · [CitizenApp en red](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

El código propio independiente adopta [MIT](../../../../LICENSE), y el código y las dependencias de terceros conservan sus respectivas licencias.

---

Esta traducción es una traducción automática; los comandos, rutas y nombres de interfaces siguen siendo los mismos y el significado técnico está sujeto al texto original en chino simplificado. [简体中文](../../../../README.md)
