// The page in Spanish. The app itself speaks English and Ukrainian, so its own words stay English here.
import { en } from './en';
import type { Copy } from './types';

export const es: Copy = {
  meta: {
    title: 'Vortex: app gratis y de código abierto para el notch del Mac',
    description:
      'Temporizador, historial del portapapeles, estante de archivos, tareas y texto de pantalla (OCR) y claves para Claude Code en tu notch. Gratis y de código abierto.',
    imageAlt: `Una galaxia de puntos blancos con dos ojos en el centro, bajo el notch de un MacBook; debajo se lee «Vortex» y «${en.hero.tagline}»`,
  },
  skip: 'Ir al contenido',
  menu: {
    home: 'Inicio de Vortex',
    nav: [
      { ...en.menu.nav[0], label: 'Funciones' },
      { ...en.menu.nav[1], label: 'Privacidad' },
      { ...en.menu.nav[2], label: 'Código abierto' },
      { ...en.menu.nav[3], label: 'Preguntas' },
    ],
    navLabel: 'Secciones',
    open: 'Menú',
    github: en.menu.github,
    download: 'Descargar',
    language: 'Idioma',
  },
  notch: {
    open: 'Abrir la demo de Vortex',
    close: 'Cerrar la demo de Vortex',
    window: 'Demo de Vortex',
    hint: 'Apunta al notch',
    hintTouch: 'Toca el notch',
  },
  hero: {
    about: 'App gratis y de código\u00a0abierto para el notch del\u00a0Mac · macOS\u00a014+ · Apple\u00a0silicon',
    wordmark: en.hero.wordmark,
    tagline: 'Pon a trabajar el notch de tu MacBook.',
    lead: 'Un temporizador, el historial del portapapeles, un estante para archivos, tareas y texto desde tu pantalla, y claves que Claude Code puede usar sin verlas. Añade solo lo que necesites y ordena Home a tu manera. Se abre con solo pasar el puntero.',
    download: 'Descargar para Mac',
    star: 'Dar estrella en GitHub',
    note: (version: string) => `Versión ${version} · Gratis · Licencia GPLv3`,
    pause: 'Pausar la animación',
    play: 'Reproducir la animación',
  },
  timer: {
    ...en.timer,
    title: (clock: string, paused: boolean) => `${clock}${paused ? ' · En pausa' : ''} · Vortex`,
    titleUp: 'Se acabó el tiempo · Vortex',
    left: (minutes: number) => (minutes === 1 ? 'Queda 1\u00a0minuto' : `Quedan ${minutes}\u00a0minutos`),
  },
  demo: { ...en.demo, note: 'Publicar la versión antes de la reunión diaria' },
  chapter: {
    pause: 'Pausar la demo',
    play: 'Reproducir la demo',
  },
  open: {
    title: 'Apunta al notch.',
    titleQuiet: 'Vortex se abre.',
    body: 'La ventana se despliega desde el notch en cuanto llega el puntero: arriba, el temporizador; debajo, el portapapeles y tus archivos. Aparta el puntero y se recoge.',
  },
  features: {
    title: 'Solo lo que necesitas.',
    titleQuiet: 'Cámbialo cuando quieras.',
    text: 'Eliges tus funciones al configurar Vortex, y más tarde añades o quitas las que quieras. **Una función que no has añadido no se ejecuta**, y Vortex no pide ningún permiso para ella.',
    more: 'Ver cómo funciona',
    agents: {
      ...en.features.agents,
      title: 'Responde a Claude Code desde el notch.',
      body: 'Cuando Claude te hace una pregunta o necesita tu permiso, sale una tarjeta del notch. Haz clic en una respuesta y Claude sigue trabajando.',
    },
    ukraine: {
      label: 'Para Ucrania',
      title: 'Alertas aéreas y cortes de luz.',
      body: 'Mira dónde hay una alerta ahora mismo, si afecta a tu municipio, cuándo se va la luz y cuándo vuelve, según el horario previsto. Vortex no sustituye a las sirenas ni a la app oficial.',
    },
    timer: {
      ...en.features.timer,
      title: 'Un temporizador para concentrarte, en tu notch.',
      body: 'Gira la rueda, pulsa «Start» y el tiempo restante se queda en el notch mientras trabajas. Cuando se acaba, Vortex reproduce un sonido y hace parpadear el notch hasta que pases el puntero.',
    },
    shelf: {
      ...en.features.shelf,
      title: 'Un estante para tus archivos.',
      body: 'Suelta archivos en el notch y arrástralos después a un navegador, un chat o un formulario de subida. Indícale a Vortex tu carpeta de compilaciones y cada .ipa, .apk o .aab nuevo aparecerá en el estante por sí solo.',
    },
    clipboard: {
      ...en.features.clipboard,
      title: 'El historial del portapapeles, siempre a mano.',
      body: 'Textos, enlaces, imágenes y archivos, durante un mes o el tiempo que quieras. Haz clic en uno para volver a copiarlo, o búscalo, incluso por las palabras de una captura. Lo que los gestores de contraseñas marcan como secreto nunca se guarda en el disco.',
    },
    screentext: {
      ...en.features.screentext,
      title: 'Copia el texto que no se puede seleccionar.',
      body: 'Una captura en un chat, un fotograma de un vídeo, un error: pulsa «Copy Text», encuádralo y el texto ya está en tu portapapeles. Un código QR da su enlace o su texto. La lectura se hace en tu Mac, con Apple Vision.',
    },
    tasks: {
      ...en.features.tasks,
      title: 'Convierte cualquier cosa de tu pantalla en una tarea.',
      body: 'Pulsa tu atajo, encuadra lo que importa y pulsa Retorno. Vortex guarda la imagen con la app, el título de la ventana y la dirección de la página, y la búsqueda encuentra la tarea por cualquier palabra de la imagen.',
    },
    keys: {
      ...en.features.keys,
      title: 'Claves que Claude Code puede usar, pero nunca ver.',
      body: 'Las URL de bases de datos, los tokens de API y las contraseñas se quedan en tu llavero. Claude Code escribe {{name}} donde va el valor; Vortex ejecuta el comando y quita el valor de la salida. La primera vez que una sesión usa una clave, la autorizas desde el notch.',
    },
    keyboard: {
      ...en.features.keyboard,
      title: 'Bloquea el teclado para limpiarlo.',
      body: 'Un botón bloquea las letras, Esc, la fila de funciones, el brillo y el sonido. El ratón y el trackpad siguen funcionando, así que con un clic recuperas el teclado. Solo Touch ID y Caps Lock siguen activos: macOS no deja que ninguna app los bloquee.',
    },
    home: {
      ...en.features.home,
      title: 'Ordena Home a tu manera.',
      body: 'Home es una cuadrícula de widgets, y cabe uno más junto al notch. Arrastra un widget y los demás le hacen sitio. Elige su tamaño, añade lo que uses y quita lo demás.',
    },
    films: {
      open: 'El puntero llega al notch de un MacBook y debajo se abre Vortex: arriba, un temporizador; debajo, el portapapeles y el estante.',
      agents: 'La pregunta de Claude sale del notch en una tarjeta con tres respuestas, y un clic elige una. Después Claude pide ejecutar un comando, y un clic en «Allow» lo autoriza.',
      ukraine: 'Un mapa de Ucrania muestra los raiones en alerta aérea; después, un horario muestra los cortes de luz hora a hora.',
      timer: 'El puntero inicia un temporizador de cinco minutos, Vortex se cierra y el tiempo restante corre junto al notch.',
      shelf: 'Una imagen se arrastra desde el escritorio hasta el notch. Vortex se abre en el estante y, al soltarla allí, la imagen queda como una miniatura.',
      clipboard: 'El historial del portapapeles: texto, comandos y una captura. La búsqueda «build» encuentra una nota y las palabras de la captura.',
      screentext: 'Con la pantalla congelada, un recuadro rodea un error en una captura y el notch indica que se han copiado tres líneas.',
      tasks: 'Un recuadro rodea un mensaje de un chat, que se convierte en tarea, y la búsqueda «ipad» la encuentra.',
      keys: 'Sale una tarjeta del notch: «Use the key deploy-token?», con el comando completo debajo. El puntero hace clic en «Allow» y la tarjeta desaparece.',
      keyboard: 'Todas las teclas están bloqueadas. Las del dibujo se iluminan al limpiar las de verdad, y un clic vuelve a activar el teclado.',
      home: 'En el editor de Home, el portapapeles y el estante se intercambian el sitio, y el estante se hace más pequeño.',
    },
  },
  copyCommand: {
    copy: 'Copiar',
    copied: 'Copiado',
  },
  more: {
    title: 'Se adapta a tu forma de trabajar.',
    titleQuiet: 'Con o sin notch, con atajos o con scripts.',
    items: [
      {
        ...en.more.items[0],
        title: '¿Sin notch? No pasa nada.',
        text: 'Si tu Mac no tiene notch o usas una pantalla externa, Vortex se abre bajo su icono de la barra de menús, y el temporizador aparece junto al icono.',
      },
      {
        ...en.more.items[1],
        title: 'Atajos a tu gusto.',
        text: 'Abre Vortex, salta a cualquier pestaña o empieza una tarea con los atajos que elijas. Vortex no ocupa ninguno por defecto.',
      },
      {
        ...en.more.items[2],
        title: 'Desde tus scripts.',
        text: '`open -a Vortex <files>` pone archivos en el estante sin abrir la ventana.',
      },
      {
        ...en.more.items[3],
        title: 'Herramientas para una sola cosa.',
        text: 'Tras el botón de las utilidades de Home: la limpieza del teclado, Screen Text y Stay Awake, que mantiene tu Mac despierto incluso con la tapa cerrada.',
      },
      { ...en.more.items[4], title: 'Claro y oscuro.', text: 'Vortex sigue el modo claro u oscuro de tu Mac, o mantiene el que elijas.' },
      {
        ...en.more.items[5],
        title: 'Inglés y ucraniano.',
        text: 'Vortex habla los dos: el idioma de tu Mac o el que elijas en «Settings».',
      },
    ],
  },
  privacy: {
    title: 'Funciona sin internet.',
    titleQuiet: 'Tus datos se quedan en tu Mac.',
    body: 'Las funciones principales no necesitan internet. Sin analíticas, sin buscar actualizaciones, sin cuentas. Una función que necesita internet, como Air Alerts, lo indica antes de que la añadas, y su página muestra a dónde se conecta.',
    facts: [
      { label: 'Tus datos', text: en.privacy.facts[0].text },
      { label: 'Tus secretos', text: 'tu llavero de inicio de sesión' },
      { label: 'Reconocimiento de texto', text: 'en tu Mac' },
      { label: 'Lo que escucha', text: 'dos cosas, solo en tu Mac: un servidor MCP para Claude Code, con token, y un archivo de socket para responder a Claude Code desde el notch (Agents), que solo tu cuenta puede abrir' },
      { label: 'La regla', text: 'la compilación falla si aparece código de red fuera de esas dos y de un único cliente' },
      { label: 'Claude Code', text: 'Vortex ejecuta `claude` solo para conectarse, comprobarlo o deshacerlo y para ver qué chats tienes abiertos' },
      { label: 'Este sitio web', text: 'sin cookies, sin analíticas, sin peticiones a terceros' },
    ],
    figure: {
      ...en.privacy.figure,
      label: 'Sin analíticas, sin buscar actualizaciones, sin cuentas. Claude Code se conecta a Vortex en 127.0.0.1.',
      mac: 'Tu Mac',
      blocked: ['Analíticas', 'Actualizaciones', 'Cuentas'],
    },
  },
  openSource: {
    title: 'Gratis y de código abierto.',
    titleQuiet: 'GPLv3. Léelo, compílalo, modifícalo. Lo que compartas sigue abierto.',
    body: (features: number) => `Vortex es una app nativa de Mac escrita en Swift 6 y SwiftUI, y basada en The Composable Architecture. Cada una de sus ${features} funciones es un módulo con todo lo suyo: su pestaña o su botón entre las utilidades de Home, sus widgets, ajustes, tablas y documentación. Borra la carpeta de una función y las líneas que la registran, y el resto sigue compilando.`,
    commands: en.openSource.commands,
    note: (readme: string) => `Necesitas Xcode. [El README](${readme}) explica cómo conservar los permisos entre compilaciones.`,
    code: 'Ver el código en GitHub',
    contribute: 'Cómo contribuir',
    figure: {
      ...en.openSource.figure,
      label: 'Las funciones de Vortex como módulos: se quita una cada vez y el resto sigue compilando.',
    },
  },
  download: {
    title: 'Descarga Vortex para Mac.',
    titleQuiet: 'Gratis. macOS\u00a014 o posterior, con Apple\u00a0silicon.',
    button: (version: string) => `Descargar Vortex ${version}`,
    meta: (version: string) => `Versión ${version} · un zip de GitHub Releases · licencia GPLv3`,
    firstTitle: 'Abrirlo por primera vez',
    // Buttons and settings as macOS names them in Spanish (Spain); Latin American Spanish says "Listo",
    // "Configuración del Sistema" and "Abrir de todos modos".
    steps: [
      'Descomprímelo y abre Vortex. macOS lo bloquea: Vortex no está certificado por Apple, y para eso hace falta una cuenta de desarrollador de pago. Haz clic en «Aceptar», o en «Cancelar» en macOS\u00a014.',
      'Abre Ajustes del Sistema › Privacidad y seguridad, desplázate hasta Seguridad y haz clic en «Abrir igualmente» junto al mensaje sobre Vortex. En macOS\u00a014 también puedes hacer clic en Vortex con la tecla Control pulsada y seleccionar «Abrir».',
      'Vortex se ofrece a moverse a Aplicaciones y luego te guía por su configuración.',
    ],
    terminal: 'O instálalo en Terminal, sin estos pasos:',
    install: en.download.install,
    permissionsTitle: 'Todos los permisos son opcionales',
    permissions: [
      { name: 'Notificaciones', use: 'el final del temporizador, las alertas aéreas y los cortes de luz en Ucrania' },
      { name: 'Accesibilidad, llamada Control de dispositivos y acceso a datos en macOS\u00a027.0–\u206027.2', use: 'limpieza del teclado' },
      { name: 'Grabación de pantalla', use: 'tareas desde la pantalla y Screen Text' },
      { name: 'Automatización, por navegador', use: 'la dirección de la página de una tarea; macOS pregunta la primera vez' },
      { name: 'Pegar desde otras apps', use: 'historial del portapapeles, solo en las versiones de macOS que lo piden' },
    ],
    permissionsNote:
      'Vortex te guía por ellos la primera vez que lo abres. Si una función tiene su permiso desactivado, muestra un aviso amarillo: haz clic en él para activarlo.',
    phone: {
      note: 'Vortex funciona en Mac. Envíate el enlace y descárgalo allí.',
      share: 'Enviar a mi Mac',
      copied: 'Enlace copiado',
      shareTitle: 'Vortex — pon a trabajar el notch de tu MacBook',
    },
  },
  faq: {
    title: 'Preguntas.',
    titleQuiet: 'Respuestas directas.',
    more: (issues: string) => `¿Algo más? [Pregunta en GitHub](${issues}).`,
    items: (contributing: string, widgets: string) => [
      { q: '¿Vortex es gratis?', a: 'Sí. Vortex es gratis y de código abierto con licencia GPLv3, sin suscripción y sin cuenta.' },
      {
        q: '¿Funciona si mi Mac no tiene notch, como el MacBook Neo?',
        a: 'Sí. Si tu Mac no tiene notch o usas una pantalla externa, Vortex se abre bajo su icono de la barra de menús, y el temporizador y los demás indicadores aparecen junto al icono.',
      },
      {
        q: '¿En qué Mac funciona Vortex?',
        a: 'En Mac con Apple silicon, del M1 en adelante, y macOS\u00a014 Sonoma o posterior. No funciona en Mac con procesador Intel.',
      },
      {
        q: '¿Vortex recopila datos?',
        a: 'No. No hay analíticas, ni búsqueda de actualizaciones, ni cuentas. Tus datos se quedan en `~/Library/Application Support/Vortex` y tus secretos, en tu llavero de inicio de sesión.',
      },
      {
        q: '¿Puedo desactivar lo que no necesito?',
        a: 'Sí. Al configurarlo eliges tus funciones, con las recomendadas ya marcadas, y después puedes añadir o quitar cualquiera en «Features», la pieza de puzle de la barra lateral. Una función que no has añadido no se ejecuta, y Vortex no pide ningún permiso para ella. Una función que quitas conserva sus datos hasta que los borres con «Erase Data…» en su página.',
      },
      {
        q: '¿Por qué macOS no me deja abrir Vortex?',
        a: 'Vortex no está certificado por Apple, y para eso hace falta una cuenta de desarrollador de pago. Abre Ajustes del Sistema › Privacidad y seguridad y haz clic en «Abrir igualmente» junto al mensaje sobre Vortex. En macOS\u00a014 también puedes ir a Aplicaciones, hacer clic en Vortex con la tecla Control pulsada y seleccionar «Abrir».',
      },
      {
        q: '¿Cómo puede Claude Code usar una clave sin verla?',
        a: 'Le pones un nombre a la clave en Vortex. Claude Code escribe `{{name}}` donde va el valor y envía el comando a Vortex a través de un servidor MCP local. Vortex lo ejecuta en tu shell con el valor de tu llavero y luego quita ese valor de la salida, así que Claude recibe el resultado, nunca la clave.',
      },
      {
        q: '¿Debería guardar claves de producción en Vortex?',
        a: 'Tú decides. El valor nunca llega a Claude, y cada clave necesita tu permiso una vez por sesión. Pero Claude ve lo que devuelve un comando, un valor codificado a propósito no se detecta en la salida y, mientras un comando se ejecuta, otros programas de tu Mac pueden ver el valor.',
      },
      {
        q: '¿En qué se diferencia Vortex de NotchNook, Boring Notch y otras apps tipo Dynamic Island?',
        a: 'Vortex está pensado para el trabajo: respuestas a Claude Code desde el notch, claves que Claude usa sin verlas, un estante para compilaciones y archivos, tareas y texto desde tu pantalla, un temporizador y el historial del portapapeles. Es de código abierto con licencia GPLv3. No tiene controles de música ni calendario. [Compara las tres lado a lado](../notchnook-alternative/) (en inglés).',
      },
      {
        q: '¿Cómo actualizo Vortex?',
        a: 'Vuelve a ejecutar el comando en Terminal, o descarga la nueva versión y ábrela: Vortex ocupa el lugar de la anterior en Aplicaciones. Todas las versiones se firman con el mismo certificado, así que tus permisos se mantienen; solo el llavero vuelve a preguntar, una vez por clave. «Check for Updates», en «Settings» › «General», abre la versión más reciente.',
      },
      {
        q: '¿Puedo añadir mi propia función o un widget para Home?',
        a: `Sí. Copia \`Features/_Template\`, o \`Features/_UtilityTemplate\` para una utilidad, cámbiale el nombre y añádela al paquete y al registro. Una función puede traer hasta dos widgets para Home. [CONTRIBUTING.md](${contributing}) te guía paso a paso, y su [guía de widgets](${widgets}) explica cada paso de un widget.`,
      },
    ],
  },
  footer: {
    tagline: 'Vortex — pon a trabajar el notch de tu MacBook.',
    nav: 'Proyecto',
    github: en.footer.github,
    releases: 'Versiones',
    contributing: 'Contribuir',
    license: 'Licencia GPLv3',
    copyright: en.footer.copyright,
    tracking: 'Este sitio tampoco te rastrea. Sin cookies ni analíticas.',
    languages: 'Idiomas',
  },
  guides: {
    title: 'Guías',
    read: 'Lee la guía:',
    inEnglish: '(en inglés)',
    inUkrainian: '(en ucraniano)',
    breadcrumb: 'Ruta de navegación',
    contents: 'En esta página',
    updated: (date: string) => `Actualizado el ${date}`,
    questions: 'Preguntas',
    film: 'Verlo en acción',
  },
};
