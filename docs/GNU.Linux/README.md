# :robot:

Esto, que empezó como una chuleta de cosas por hacer cuando instalaba la distribución de elementaryOS en un ordenador nuevo, ha crecido hasta convertirse en un chuletón que automatiza (hasta donde es posible) las cosas que hago cuando instalo Debian, Ubuntu, Fedora, RHEL o una de sus derivadas en un ordenador nuevo.

```console
SCRIPT DE CONFIGURACIÓN LINUX
manuel@Ubuntu 25.10
git: manuel@oficina | Chrome | VSCode
Agentes: Claude, Vibe, OpenCode, Coding Helper | Contexto: enlazado
==============================================

1)  Todo!                                     2)  Dependencias básicas
3)  Configurar Git                            4)  Google Chrome
5)  JDK & graphviz                            6)  PlantUML
7)  Visual Studio Code                        8)  Agentes de IA, bundungun y corral
9)  GitHub CLI                                10) Configurar firma GPG
11) Spotify                                   12) VLC
13) Utilitarios                               14) oh-my-posh
15) Carpeta ~/misRepos                        16) Contexto de agentes y repos
17) Limpiar sistema                           18) Quitar bloatware
19) SysInfo                                   20) Ver estado
21) Ollama headless (target + modo-texto)     22) Escritorios, Konsole y capturas (KDE)
23) Tailscale                                 24) Comprobar Java, Secure Boot y kernels
25) Quitar efectos y animaciones (KDE)
99)  Salir                                    

Ingresa tu opción:
```

## Instalación rápida

### Completa (hace preguntas durante la instalación)
```bash
curl -fsSL https://raw.githubusercontent.com/mmasias/mmasias/main/docs/GNU.Linux/setup-linux.sh | bash
```

### Interactiva (menú de opciones)
```bash
wget https://raw.githubusercontent.com/mmasias/mmasias/main/docs/GNU.Linux/setup-linux.sh
bash setup-linux.sh
```

> TsP / TpR: 20 min / 30 min
>
> TsP: Tiempo en ser productivo | TpR: Tiempo productividad recuperada
>
> **Actualizado**: menú extendido (PlantUML, GitHub CLI, agentes de IA, utilitarios DOSBox-X/Jorts y, si se quiere, KDEnLive/VirtualBox), limpieza avanzada de bloatware, carpeta `~/misRepos`, contexto de los agentes, pinentry GPG
>
> Agradecimientos a [Claude (Anthropic)](https://claude.ai) y [Codex (OpenAI)](https://platform.openai.com/docs/assistants/coding) por ayudar a iterar el [archivo de instalación](setup-linux.sh) que realiza todo esto.

Las secciones siguientes son solo para instalación manual o puntual. Si ya usas el script, no necesitas repetirlas.

## Funcionalidades destacadas del script

### ¿Qué hace ahora el script?

- Detecta la distro y adapta cada instalación. Solo admite las que usan `apt` (Debian/Ubuntu) o `dnf` (Fedora). En cualquier otra se detiene antes de tocar nada.
- Instala Chrome; luego pausa para que lo configures como predeterminado e inicies sesión en GitHub.
- Configura Git (nombre/email), GPG con pinentry según escritorio y GitHub CLI + extensión Classroom.
- Java (elige versión), graphviz, PlantUML; VSCode.
- Node.js v24 vía nvm, agentes de IA (Claude Code con su instalador nativo, Mistral Vibe, OpenCode y Coding Helper), utilitarios (tree/htop/fastfetch/bat/fd/rg/tmux/vim/eza), DOSBox-X y Jorts. KDEnLive y VirtualBox se preguntan.
- oh-my-posh con temas y Nerd Fonts (FiraCode/Meslo) automáticas.
- En KDE Plasma 6: 8 escritorios virtuales con `Meta+1..8` (ir) y `Meta+Shift+1..8` (enviar la ventana), activos al volver a iniciar sesión, perfil de Konsole con JetBrainsMono a 16 pt y capturas con Spectacle: `Meta+Shift+S` selecciona una región y la copia al portapapeles.
- Opcional en KDE Plasma 6 (opción 25, fuera de "Todo!"): desactiva efectos de KWin, animaciones, pantalla de bienvenida y cursor de arranque, con copia previa de la configuración, y pone opacos los paneles y sus menús.
- Tailscale (instala y activa el servicio; el inicio de sesión es manual: `sudo tailscale up`).
- En Fedora, al terminar: iguala las versiones de `java` y `javac`, avisa si falta registrar la clave de VirtualBox en Secure Boot y comprueba que todos los kernels tienen initramfs antes de reiniciar.
- Crea `~/misRepos` y deja el terminal apuntando allí.
- Contexto de los agentes (opción 16): clona el repositorio privado `myClaudeContext` y ejecuta su `bootstrap.sh`, que clona las asignaturas en `~/misRepos/_ASIGNATURAS` y enlaza las instrucciones de cada agente. Necesita sesión en GitHub (opción 9); sin acceso al repositorio, se omite.
- Limpieza de bloatware (Firefox, LibreOffice, Thunderbird) opcional y limpieza de paquetes/cache.

### Terminator con layout "sabios"

El script configura automáticamente Terminator con un layout personalizado de 3 paneles que ejecuta los agentes de IA:

- **Izquierda, a toda la altura**: Claude Code (`claude`)
- **Arriba a la derecha**: Mistral Vibe (`vibe`)
- **Abajo a la derecha**: OpenCode (`opencode`)

La configuración incluye la fuente JetBrainsMono Nerd Font Mono SemiBold 13 y se guarda en `~/.config/terminator/config`.

Es acceso manual directo a cada agente: cada panel es una sesión interactiva independiente, no refleja cómo Claude Code orquesta a los demás vía CORRAL/MCP en el uso diario. Para eso está el lanzador `corral` (ver abajo).

### Lanzador bundungun

|![](/images/bundungunLogo.png)|![](/images/bundungun2026.png)|
|-|-|

El script crea un lanzador llamado `bundungun` en `~/.local/bin/` que:

- Lanza Terminator con el layout "sabios" (3 paneles con agentes IA)
- Se ejecuta desde cualquier directorio conservando tu ubicación actual
- Abre los 3 agentes de IA listos para usar en un solo comando

Uso:
```bash
bundungun
```

El script se asegura de que `~/.local/bin` esté en tu PATH automáticamente.

#### bundungun --debate

```bash
bundungun --debate "¿Monolito o microservicios para tres personas?"
```

Los tres agentes debaten por turnos sobre el tema, con un moderador, y se puede intervenir antes de cada réplica. Qué hace y cómo se lee: [bundungún --debate](/docs/ai/bundungunDebate.md).

- El programa es [`bundungun/debate.py`](bundungun/debate.py) y se instala en `~/.local/share/bundungun/`.
- Las actas quedan en `~/misRepos/corral/tasks/bundungun-debate/debates/`.
- Necesita Claude Code, Mistral Vibe y OpenCode con la sesión iniciada. Con `pandoc`, además, ofrece abrir el acta en el navegador.
- El texto llega a tres proveedores: nada privado.

Para actualizar solo Terminator, `bundungun` y `corral`, sin menú ni preguntas (guarda copia de la configuración de Terminator):

```bash
curl -fsSL https://raw.githubusercontent.com/mmasias/mmasias/main/docs/GNU.Linux/setup-linux.sh | bash -s -- --lanzadores
```

### Lanzador corral

El script crea además un lanzador `corral` en `~/.local/bin/` pensado para el modo de trabajo real con CORRAL: Claude Code orquesta a los becarios vía MCP (`opencode_run_async`, etc.) en vez de que cada uno se maneje en su propia terminal. El layout tiene:

- **Panel izquierdo (grande)**: Claude Code (`claude`), el orquestador.
- **Columna derecha**: un panel de solo lectura con la actividad de OpenCode, en fuente reducida (JetBrainsMono Nerd Font Mono SemiBold 9).

El panel de la derecha ejecuta `corral-tail opencode`, un script también creado en `~/.local/bin/` que muestra la actividad del encargo más reciente de ese becario (`~/.local/share/corral/jobs/<id>/log`) y cambia solo al siguiente. Los encargos terminados antes de abrir el panel no se muestran. Si `~/mcp-servers/<agente>_mcp.py` no existe en la máquina (CORRAL no desplegado ahí), el panel lo avisa y no falla.

Uso:
```bash
corral            # abre el layout, sin borrar nada
corral --reset    # borra antes los encargos ya terminados
```

Cada encargo guarda su respuesta y su log en su propia carpeta, y el servidor de CORRAL borra los terminados hace más de 7 días.

> El servidor MCP de OpenCode lo despliega `myClaudeContext` (opción 16) con el instalador de pyCorral.

### Verificación de estado (Opción 20)

El script incluye una función completa de diagnóstico que muestra el estado de instalación de todos los componentes:

```console
======================================
  ESTADO DE INSTALACIÓN
======================================
Distribución: ubuntu (debian)

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
HERRAMIENTAS BÁSICAS
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
curl:                                    ✓ INSTALADO
wget:                                    ✓ INSTALADO
git:                                     ✓ INSTALADO
unzip:                                   ✓ INSTALADO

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
Contexto de agentes:                     ✓ CONFIGURADO
```

Incluye verificaciones de:
- Herramientas básicas (curl, wget, git, unzip)
- Configuración de Git y GPG
- Navegador (Chrome)
- IDE (VS Code)
- Herramientas de desarrollo (Java, graphviz, PlantUML, GitHub CLI)
- Multimedia (Spotify, VLC, KDEnLive)
- Utilidades (Node.js, npm, nvm, tree, htop, fastfetch, bat, ripgrep, tmux, vim, eza, bundungun, corral, Terminator, VirtualBox, DOSBox-X)
- Personalización (oh-my-posh)
- Agentes de IA y su contexto
- Carpeta ~/misRepos

### Pausa inteligente para configuración de navegadores

Después de instalar Chrome, el script pausa la ejecución y solicita que realices manualmente:

1. Definir el navegador por defecto del sistema
2. Iniciar sesión en GitHub en el navegador elegido (necesario para configuración de Git y GPG)

Esta pausa garantiza que los pasos siguientes (configuración de GPG, GitHub CLI) funcionen correctamente.

### Detección automática de pinentry

El script detecta automáticamente tu entorno de escritorio (KDE, GNOME, XFCE u otros) e instala y configura el pinentry correcto:

- **KDE**: `pinentry-qt`
- **GNOME**: `pinentry-gnome3`
- **Otros**: `pinentry-gtk2`

Esto evita problemas al firmar commits con GPG en diferentes entornos gráficos.

### Limpieza de configuración GPG

La opción de limpieza de sistema (17) incluye una función que:

- Detecta entradas duplicadas en `~/.gnupg/gpg-agent.conf`
- Mantiene solo los últimos valores configurados de cada parámetro
- Limpia `pinentry-program`, `default-cache-ttl` y `max-cache-ttl`

Esto evita conflictos causados por ejecuciones múltiples del script.

---

## Instalación manual (opcional)

## Instalar Chrome & Brave
Manual (si no usas el script): Chrome del [canal oficial](https://www.google.com/chrome/?platform=linux) y Brave del [canal oficial](https://brave.com/download/).

```bash
# Debian_Based distro:
# Chrome
wget -q https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
sudo dpkg -i google-chrome-stable_current_amd64.deb

# Brave
curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/brave-browser-archive-keyring.gpg] https://brave-browser-apt-release.s3.brave.com/ stable main" | sudo tee /etc/apt/sources.list.d/brave-browser-release.list
sudo apt update
sudo apt install brave-browser

# RPM_Based distro:
# Chrome
sudo tee /etc/yum.repos.d/google-chrome.repo > /dev/null <<EOF
[google-chrome]
name=google-chrome
baseurl=http://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
EOF
sudo dnf install google-chrome-stable

# Brave
sudo dnf config-manager --add-repo https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo
sudo rpm --import https://brave-browser-rpm-release.s3.brave.com/brave-core.asc
sudo dnf install brave-browser
```

## Instalar GIT

```bash
# Debian_Based distro:
sudo apt install git

# RPM_Based distro:
sudo dnf install git

# Común a las dos
git config --global user.name "nick@dondeSea" # usa algo que te ubique (casa/oficina/aula/portátil)
git config --global user.email "tu@email"
```

> [Configurar GPG para firma](GNU.Linux.GPG.md)

## Instalar gdebi, curl, jdk, graphviz, VSCode

Ya lo hace el script. Solo si quieres a mano: gdebi (Debian), curl en tu gestor, `openjdk`/`graphviz` desde repos, y VSCode desde el [link oficial](https://code.visualstudio.com/docs/setup/linux).

## Instalar Spotify

```bash
# Debian_Based distro:
curl -sS https://download.spotify.com/debian/pubkey_C85668DF69375001.gpg | sudo gpg --dearmor --yes -o /etc/apt/trusted.gpg.d/spotify.gpg
echo "deb https://repository.spotify.com stable non-free" | sudo tee /etc/apt/sources.list.d/spotify.list
sudo apt update
sudo apt install spotify-client

# RPM_Based distro (snap es la vía más estable):
sudo dnf install snapd
sudo ln -s /var/lib/snapd/snap /snap 2>/dev/null || true
sudo systemctl enable --now snapd.socket
sudo snap install spotify
# Alternativa con repo oficial:
sudo rpm --import https://download.spotify.com/debian/pubkey_7A3A762FAFD4A51F.gpg
sudo tee /etc/yum.repos.d/spotify.repo > /dev/null <<EOF
[spotify]
name=Spotify repository
baseurl=http://repository.spotify.com/rpm/stable/x86_64/
enabled=1
gpgcheck=1
gpgkey=https://download.spotify.com/debian/pubkey_7A3A762FAFD4A51F.gpg
EOF
sudo dnf install spotify-client || echo "Si falla, usa snap arriba"
```

## Instalar VLC

```bash
# Debian_Based distro:
sudo apt install vlc

# RPM_Based distro:
sudo dnf install vlc
```

### Instalar la impresora

Instalar el [Driver CQue DEB](https://www.canon.es/support/products/imagerunner/imagerunner-advance-c5235i.html?type=drivers&driverdetailid=tcm:86-1894069&os=linux%20%2864-bit%29&language=es)

```bash
sudo systemctl stop cups
sudo vi /etc/cups/printers.conf
# Editar la IP
sudo systemctl restart cups
```

> #notaMental: 213, iR-ADV C5235/5240 UFR II

#### Semi-Auto

- [Drivers](https://drive.google.com/drive/folders/1HjncE-cJPyxzEuDZsfUW21V7-b5mSSA3?usp=sharing)
- [Config](../images/impresoraCanonGNU.png)

### Instalar oh-my-posh

```bash
# Debian_Based distro y RPM_Based distro:
sudo wget https://github.com/JanDeDobbeleer/oh-my-posh/releases/latest/download/posh-linux-amd64 -O /usr/local/bin/oh-my-posh
sudo chmod +x /usr/local/bin/oh-my-posh
mkdir ~/.poshthemes
wget https://github.com/JanDeDobbeleer/oh-my-posh/releases/latest/download/themes.zip -O ~/.poshthemes/themes.zip
unzip ~/.poshthemes/themes.zip -d ~/.poshthemes
chmod u+rw ~/.poshthemes/*.omp.*
rm ~/.poshthemes/themes.zip
```

Nerd Fonts incluidas automáticamente: [FiraCode](https://github.com/ryanoasis/nerd-fonts/releases/download/v3.1.1/FiraCode.zip) && [MesloLG](https://github.com/ryanoasis/nerd-fonts/releases/download/v3.1.1/Meslo.zip) (el script las descarga e instala automáticamente)

Tema: nordtron

<img width="434" alt="image" src="https://user-images.githubusercontent.com/8528047/215170894-5f288539-7a31-45c2-b4fb-bd557a14e3b5.png">

En ```.bashrc```

```
eval "$(oh-my-posh init bash --config /home/USERNAME/.poshthemes/nordtron.omp.json)"
```

## Otros utilitarios interesantes

```bash
# Debian_Based distro:
sudo apt install tree htop fastfetch bat fd-find ripgrep tmux vim
# eza no está en los repos oficiales, instálalo con cargo
sudo apt install cargo && cargo install eza
sudo apt install kdenlive virtualbox virtualbox-ext-pack || sudo apt install virtualbox
# DOSBox-X y Jorts (notas adhesivas) van mejor por flatpak:
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub com.dosbox_x.DOSBox-X page.codeberg.elly_code.jorts

# RPM_Based distro:
sudo dnf install tree htop fastfetch bat fd-find ripgrep tmux vim gcc gcc-c++ make
sudo dnf install eza || (sudo dnf install cargo && cargo install eza)
sudo dnf install kdenlive VirtualBox
# DOSBox-X y Jorts por flatpak (añadir Flathub si hace falta)
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub com.dosbox_x.DOSBox-X page.codeberg.elly_code.jorts
```

## Node.js (nvm)

```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
nvm install 24
```

## Agentes IA (CLI)

Claude Code tiene instalador propio, Mistral Vibe necesita `uv` y los demás, Node/npm:

```bash
curl -fsSL https://claude.ai/install.sh | bash
npm install -g opencode-ai @z_ai/coding-helper
uv python install 3.13
uv tool install --python 3.13 mistral-vibe
```

## PlantUML

```bash
# Debian_Based distro:
sudo apt install plantuml graphviz

# RPM_Based distro:
sudo dnf install plantuml graphviz

# Si no está en repos, descargar JAR
sudo mkdir -p /opt/plantuml
sudo curl -L -o /opt/plantuml/plantuml.jar https://github.com/plantuml/plantuml/releases/download/v1.2024.8/plantuml-1.2024.8.jar
sudo tee /usr/local/bin/plantuml >/dev/null <<'EOF'
#!/bin/bash
java -jar /opt/plantuml/plantuml.jar "$@"
EOF
sudo chmod +x /usr/local/bin/plantuml
```

## Antigravity IDE

```bash
# Debian_Based distro:
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://us-central1-apt.pkg.dev/doc/repo-signing-key.gpg | sudo gpg --dearmor -o /etc/apt/keyrings/antigravity-repo-key.gpg
echo "deb [signed-by=/etc/apt/keyrings/antigravity-repo-key.gpg] https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev/ antigravity-debian main" | sudo tee /etc/apt/sources.list.d/antigravity.list
sudo apt update && sudo apt install antigravity

# RPM_Based distro:
sudo tee /etc/yum.repos.d/antigravity.repo <<'EOL'
[antigravity-rpm]
name=Antigravity RPM Repository
baseurl=https://us-central1-yum.pkg.dev/projects/antigravity-auto-updater-dev/antigravity-rpm
enabled=1
gpgcheck=0
EOL
sudo dnf makecache && sudo dnf install antigravity
```

## Carpeta de repos y contexto de los agentes

```bash
gh auth login && gh auth setup-git
git clone https://github.com/mmasias/myClaudeContext ~/misRepos/myClaudeContext
bash ~/misRepos/myClaudeContext/bootstrap.sh
```

En tu shell (`.bashrc`/`.zshrc`), puedes añadir:

```bash
if [ "$PWD" = "$HOME" ]; then
  cd ~/misRepos 2>/dev/null || true
fi
```

## Quitar bloatware (opcional)

El script ofrece purgar Firefox, LibreOffice y Thunderbird (y sus idiomas) y marcar que no se reinstalen. Manualmente:

```bash
# Debian_Based distro:
sudo apt purge -y firefox firefox-esr libreoffice* thunderbird
sudo apt autoremove --purge -y && sudo apt autoclean

# RPM_Based distro:
sudo dnf remove -y firefox libreoffice* thunderbird
sudo dnf autoremove -y && sudo dnf clean all
```

### Tema (KDE)

[Future](https://store.kde.org/p/1491484)
Utterly Nord Ligth Solid

## Configuración Github classroom

```bash
# Debian_Based distro:
sudo apt install gh

# RPM_Based distro:
sudo dnf install gh

# Común a las dos
gh auth login
gh extension install github/gh-classroom
gh classroom list
gh classroom clone student-repos
```

## Otras utilidades

- https://flathub.org/apps/com.vixalien.sticky
- 
