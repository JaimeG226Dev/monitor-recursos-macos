<p align="center">
  <img src="docs/icono.png" width="110" alt="Icono de Monitor de Recursos">
</p>

<h1 align="center">Monitor de Recursos</h1>

<p align="center">
  Widget para el escritorio de macOS que muestra de un vistazo el uso de CPU, memoria, disco, batería y red de tu Mac.<br>
  Incluye un monitor en tiempo real en la barra de menús.
</p>

<p align="center">
  <img src="docs/small.png" width="170" alt="Widget pequeño">
  <img src="docs/medium.png" width="360" alt="Widget mediano">
</p>
<p align="center">
  <img src="docs/large.png" width="360" alt="Widget grande">
</p>

## Características

- **Widget en tres tamaños** para el escritorio o el Centro de Notificaciones:
  - **Pequeño**: anillos de CPU, RAM, disco y batería.
  - **Mediano**: lo mismo con detalle, más velocidad de red y tiempo encendido.
  - **Grande**: además, uso por núcleo, desglose de memoria (apps, fija y comprimida), estado térmico y carga media.
- **Colores de alerta**: los indicadores pasan a naranja por encima del 75 % de uso y a rojo por encima del 90 %.
- **Botón ↻** en el propio widget para volver a medir al instante.
- **Monitor en tiempo real** en la barra de menús, con CPU y RAM actualizadas cada segundo. Al pulsarlo se abre un panel con anillos y uso por núcleo, y desde ahí una ventana con gráficas del último minuto.
- Ligero: sin dependencias externas, usa solo las APIs del sistema (Mach, IOKit y `getifaddrs`).

> **Nota:** macOS no permite que los widgets se actualicen en tiempo real. El sistema los refresca cada pocos minutos, cuando él decide. Para ver los datos al segundo usa el monitor de la barra de menús.

## Instalación

Requisitos: **macOS 15 Sequoia o posterior**, en Mac con Apple Silicon o Intel.

1. Descarga **`MonitorDeRecursos.dmg`** desde la página de [**Releases**](../../releases/latest).
2. Abre el `.dmg` y arrastra **Monitor de Recursos** a la carpeta **Aplicaciones**.
3. Abre la app. Aparecerá un indicador en la barra de menús; la app no muestra ventana al arrancar.
4. Para añadir el widget: **clic derecho en el escritorio → «Editar widgets…»**, busca **«Monitor de recursos»**, elige el tamaño y arrástralo al escritorio.

### «No se puede abrir porque Apple no puede comprobarla»

La app es gratuita y no está firmada con un certificado de pago de Apple, así que macOS la bloquea la primera vez. Para abrirla:

- **Opción 1:** intenta abrirla una vez. Luego ve a **Ajustes del Sistema → Privacidad y seguridad**, baja hasta el mensaje sobre *Monitor de Recursos* y pulsa **«Abrir igualmente»**.
- **Opción 2 (Terminal):**
  ```bash
  xattr -dr com.apple.quarantine "/Applications/Monitor de Recursos.app"
  ```

Si el widget no aparece en la galería, abre la app una vez, espera unos segundos y vuelve a buscarlo. Si sigue sin aparecer, compílala tú mismo con tu Apple ID (ver abajo).

### Que arranque al iniciar sesión

**Ajustes del Sistema → General → Ítems de inicio → +** y añade *Monitor de Recursos*.

## Compilar desde el código

1. Abre `Monitor.xcodeproj` con **Xcode 16 o posterior**.
2. En **Signing & Capabilities**, elige tu Apple ID como *Team* en los **dos** targets: `Monitor` y `MonitorWidgetExtension`.
3. Pulsa **▶︎ Run**.

```
Shared/            Lectura de recursos (CPU, memoria, disco, red, batería) y componentes visuales
MonitorWidget/     Extensión del widget (WidgetKit)
Monitor/           App acompañante: barra de menús y ventana en tiempo real
```

## Privacidad

La app no se conecta a Internet ni recoge datos. Todo se mide en local.

## Licencia

[MIT](LICENSE).
