# :apple:

Esto es un fork del [script de configuración para GNU/Linux](../GNU.Linux/README.md), adaptado para macOS. La idea, el menú y la filosofía son los mismos: automatizar hasta donde es posible todo lo que hay que hacer cuando se configura un Mac nuevo (o cuando se reinstala). La diferencia está bajo el capó: aquí no hay `apt`, ni `dnf`, ni `pacman` — hay **Homebrew**, hay **iTerm2**, y hay **osascript** en lugar de Terminator.

```console
SCRIPT DE CONFIGURACIÓN macOS
manuel@macOS 15.4.1 (Apple Silicon (arm64))
git: manuel@macMini | Chrome | VSCode | Agentes: [C/V/O]/H
==============================================

1)  Todo!                                     2)  Dependencias básicas + Homebrew
3)  Configurar Git                            4)  Google Chrome
5)  JDK & graphviz                            6)  PlantUML
7)  Visual Studio Code                        8)  Workspace IA (Agentes + bundungun)
9)  GitHub CLI                                10) Configurar firma GPG
11) Spotify                                   12) VLC
13) Utilitarios                               14) oh-my-posh
15) Carpeta repo                              16) Contexto de los agentes
17) Limpiar sistema                           18) Quitar bloatware
19) SysInfo                                   20) Ver estado
21) Ratón y capturas                          22) Nombre del equipo y SSH
99) Salir

Ingresa tu opción:
```

## Instalación rápida

### Completa (pregunta lo necesario en el terminal)
```bash
curl -fsSL https://raw.githubusercontent.com/mmasias/mmasias/main/docs/macOS/setup-macos.sh | bash
```

### Interactiva (menú de opciones)
```bash
curl -O https://raw.githubusercontent.com/mmasias/mmasias/main/docs/macOS/setup-macos.sh
bash setup-macos.sh
```

> TsP / TpR: 20 min / 35 min
>
> TsP: Tiempo en ser productivo | TpR: Tiempo productividad recuperada
>
> **Nota**: en macOS el TpR es ligeramente mayor porque Homebrew descarga binarios en lugar de compilar (rápido), pero la primera instalación del toolchain de Xcode Command Line Tools puede añadir unos minutos la primera vez.
>
> Agradecimientos a [Claude (Anthropic)](https://claude.ai) por ayudar a portar y mantener este script desde su versión Linux.

Las secciones siguientes son solo para instalación manual o puntual. Si ya usas el script, no necesitas repetirlas.

## Qué hace el script (resumen)

- Detecta si corres en **Apple Silicon** o **Intel** y ajusta los paths de Homebrew en consecuencia.
- Instala y actualiza **Homebrew** si no está presente.
- Instala Chrome y pausa para que configures el navegador por defecto y hagas login en GitHub antes de continuar.
- Configura Git (nombre/email), GPG con **pinentry-mac** (integración con el llavero de macOS) y GitHub CLI + extensión Classroom.
- Java (elige entre Temurin 11/17/21 u OpenJDK), graphviz, PlantUML; VSCode via cask.
- Node.js v24 vía nvm, agentes de IA (Claude Code con su instalador nativo, Mistral Vibe, OpenCode y Coding Helper).
- Utilitarios: tree, htop, fastfetch, bat, fd, ripgrep, tmux, vim, eza.
- Virtualización: **UTM**, opcional.
- oh-my-posh con Nerd Fonts (FiraCode y MesloLG) instaladas via cask, tema configurable (por defecto: `gmay-manuel` si está el contexto de los agentes; si no, nordtron).
- Crea `~/misRepos` y deja el terminal apuntando allí.
- Contexto de los agentes (opción 16): clona el repositorio privado `myClaudeContext` y ejecuta su `bootstrap.sh`, que clona las asignaturas en `~/misRepos/_ASIGNATURAS`. Necesita sesión en GitHub (opción 9); sin acceso al repositorio, se omite.
- Ratón y capturas (opción 21): **LinearMouse** invierte solo la rueda del ratón, y `Opción+Mayúsculas+S` guarda la captura en `~/Pictures/Capturas` y la copia al portapapeles.
- Nombre del equipo y SSH (opción 22): cambia el nombre y guía para activar la sesión remota solo para tu usuario. Con FileVault, desde macOS 26, permite desbloquear el disco a distancia tras un reinicio.
- Limpieza de "bloatware" macOS (GarageBand, iMovie) con confirmación.

## Diferencias respecto al script de Linux

| Aspecto | GNU/Linux | macOS |
|---|---|---|
| Gestor de paquetes | apt / dnf / pacman | **Homebrew** |
| Detección del sistema | familia de distro | **arquitectura** (arm64 / x86_64) |
| Apps GUI | paquetes del repo | `brew install --cask` |
| Terminal multi-panel | Terminator | **iTerm2** |
| bundungun | `--layout=sabios` en Terminator | **osascript** (3 paneles en iTerm2) |
| GPG pinentry | gnome3 / qt / gtk (según DE) | **pinentry-mac** (llavero nativo) |
| Nerd Fonts | descarga ZIP manual | `brew install --cask font-*` |
| oh-my-posh temas | `~/.poshthemes/` | `$(brew --prefix oh-my-posh)/themes/`; el propio, en `~/.poshthemes/` |
| neofetch | neofetch | **fastfetch** (neofetch deprecado en brew) |
| Virtualización | VirtualBox | **UTM** |
| Bloatware | Firefox, LibreOffice, Thunderbird | **GarageBand, iMovie** |

## iTerm2 con layout "sabios"

Al igual que en Linux con Terminator, el script configura un workspace de 3 paneles en iTerm2. Cada panel arranca directamente un agente de IA:

- **Panel izquierdo**: Claude Code (`claude`)
- **Panel superior derecho**: Mistral Vibe (`vibe`)
- **Panel inferior derecho**: OpenCode (`opencode`)

La disposición se genera mediante AppleScript (osascript), por lo que no requiere ningún plugin adicional de iTerm2.

## Lanzador bundungun

<img src="../../images/bundungunLogo.png" width=25% align=right>

El lanzador `bundungun` funciona exactamente igual que en Linux: se ejecuta desde cualquier directorio, conserva la ubicación actual y abre los 3 agentes listos para trabajar. La diferencia interna es que en macOS usa `osascript` para orquestar iTerm2 en lugar de los argumentos de Terminator.

```bash
bundungun
```

El script instala `bundungun` en `~/.local/bin/` y se asegura de añadir esa ruta al PATH en **ambos** `~/.zprofile` y `~/.zshrc`. Esto es necesario porque en macOS los terminales abren por defecto **login shells**, que cargan `.zprofile` antes que `.zshrc`, y sin este detalle `bundungun` no sería reconocido en ventanas nuevas.

Si instalaste el script en una sesión anterior y `bundungun` no se reconoce en terminales nuevos, añádelo manualmente:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zprofile
```

### bundungun --debate

```bash
bundungun --debate "¿Monolito o microservicios para tres personas?"
```

Los tres agentes debaten por turnos sobre el tema, con un moderador, y se puede intervenir antes de cada réplica. Qué hace y cómo se lee: [bundungún --debate](/docs/ai/bundungunDebate.md).

- El programa es [el mismo que en Linux](/docs/GNU.Linux/bundungun/debate.py): aquí abre los cuatro paneles en una ventana nueva de iTerm2. Se instala en `~/.local/share/bundungun/`.
- Las actas quedan en `~/misRepos/corral/tasks/bundungun-debate/debates/`.
- Necesita Claude Code, Mistral Vibe y OpenCode con la sesión iniciada. Con `pandoc`, además, ofrece abrir el acta en el navegador.
- En Linux, OpenCode tiene un límite de memoria; en macOS no.
- El texto llega a tres proveedores: nada privado.

## Nota sobre Apple Silicon

El script detecta automáticamente la arquitectura. En Apple Silicon (`arm64`):

- Homebrew se instala en `/opt/homebrew` (en vez de `/usr/local`).
- Para virtualización se ofrece **UTM**: gratuito, nativo y disponible también en la App Store.
- El resto del toolchain funciona igual: Homebrew distribuye binarios nativos arm64 para la mayoría de las fórmulas.

## Verificación de estado (opción 20)

```console
======================================
  ESTADO DE INSTALACIÓN
======================================
Sistema: macOS 26.4.1 — Apple Silicon (arm64)

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
HERRAMIENTAS BÁSICAS
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Homebrew:                                ✓ INSTALADO
curl:                                    ✓ INSTALADO
wget:                                    ✓ INSTALADO
git:                                     ✓ INSTALADO

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
CONFIGURACIÓN DE GIT
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Git user.name:                           ✓ CONFIGURADO
Git user.email:                          ✓ CONFIGURADO
Git GPG signing:                         ✓ CONFIGURADO

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
AGENTES DE IA
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Claude Code:                             ✓ INSTALADO
Mistral Vibe:                            ✓ INSTALADO
OpenCode:                                ✓ INSTALADO
Coding Helper (Z.ai):                    ✓ INSTALADO
```
