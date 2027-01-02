#!/bin/bash

# Script de configuración para macOS
# Detecta automáticamente la arquitectura (Apple Silicon / Intel)

# Colores para mensajes
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Versiones de software (constantes para facilitar actualizaciones)
PLANTUML_VERSION="v1.2024.8"
NVM_VERSION="v0.40.3"
NODE_VERSION="24"

# Repositorio privado con el contexto de los agentes
CONTEXT_REPO="mmasias/myClaudeContext"

# Funciones de logging
info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; }
warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }

confirm() {
    read -p "${1:-¿Deseas continuar?} (s/n): " response
    case "$response" in
        [sS]) return 0 ;;
        *)    return 1 ;;
    esac
}

get_shell_rc_file() {
    local shell_name
    shell_name=$(basename "$SHELL")
    case "$shell_name" in
        bash) echo "$HOME/.bash_profile" ;;
        zsh)  echo "$HOME/.zshrc" ;;
        *)    echo "$HOME/.profile" ;;
    esac
}

# ──────────────────────────────────────────────
# Detectar arquitectura
# ──────────────────────────────────────────────
detect_arch() {
    ARCH=$(uname -m)
    if [[ "$ARCH" == "arm64" ]]; then
        ARCH_NAME="Apple Silicon (arm64)"
        BREW_PREFIX="/opt/homebrew"
    else
        ARCH_NAME="Intel (x86_64)"
        BREW_PREFIX="/usr/local"
    fi
    success "Arquitectura detectada: $ARCH_NAME"
}

# ──────────────────────────────────────────────
# Homebrew
# ──────────────────────────────────────────────
ensure_homebrew() {
    if command -v brew &> /dev/null; then
        info "Homebrew ya está instalado"
        brew update
        return 0
    fi

    info "Instalando Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    local shell_rc
    shell_rc=$(get_shell_rc_file)
    echo "eval \"\$(${BREW_PREFIX}/bin/brew shellenv)\"" >> "$shell_rc"
    eval "$("${BREW_PREFIX}/bin/brew" shellenv)"

    if command -v brew &> /dev/null; then
        success "Homebrew instalado correctamente"
    else
        error "No se pudo instalar Homebrew"
        exit 1
    fi
}

# ──────────────────────────────────────────────
# Helpers GPG (idempotentes)
# ──────────────────────────────────────────────
set_gpg_agent_option() {
    local key="$1" value="$2"
    local file="$HOME/.gnupg/gpg-agent.conf"
    mkdir -p "$HOME/.gnupg"
    [ -f "$file" ] && sed -i '' "/^${key}[[:space:]]/d" "$file"
    echo "${key} ${value}" >> "$file"
}

select_gpg_key_for_email() {
    local email="$1" key_id=""
    [[ -n "$email" ]] && \
        key_id=$(gpg --list-secret-keys --keyid-format=long --with-colons "$email" 2>/dev/null | awk -F: '/^sec/{print $5; exit}')
    [[ -z "$key_id" ]] && \
        key_id=$(gpg --list-secret-keys --keyid-format=long --with-colons 2>/dev/null | awk -F: '/^sec/{print $5; exit}')
    echo "$key_id"
}

cleanup_gpg_agent_conf() {
    local file="$HOME/.gnupg/gpg-agent.conf"
    [ ! -f "$file" ] && { info "No existe $file; nada que limpiar"; return 0; }

    local cleaned=false
    for key in "pinentry-program" "default-cache-ttl" "max-cache-ttl"; do
        if grep -q "^${key}[[:space:]]" "$file"; then
            local last_line
            last_line=$(grep "^${key}[[:space:]]" "$file" | tail -n 1)
            sed -i '' "/^${key}[[:space:]]/d" "$file"
            echo "$last_line" >> "$file"
            cleaned=true
        fi
    done

    [[ "$cleaned" == true ]] \
        && success "Limpieza de $file completada" \
        || info "No se encontraron entradas duplicadas en $file"
}

# ──────────────────────────────────────────────
# 2) Dependencias básicas
# ──────────────────────────────────────────────
install_dependencies() {
    info "Instalando dependencias básicas..."
    ensure_homebrew
    brew install curl wget git unzip
    success "Dependencias básicas instaladas"
    info "Instalando Node.js (dependencia básica)..."
    install_nodejs
}

# ──────────────────────────────────────────────
# 4) Navegadores
# ──────────────────────────────────────────────
install_chrome() {
    info "Instalando Google Chrome..."
    if [ -d "/Applications/Google Chrome.app" ]; then
        success "Google Chrome ya está instalado"
        return 0
    fi
    brew install --cask google-chrome
    success "Google Chrome instalado correctamente"
}

install_browsers() {
    install_chrome
    echo
    info "ACCIONES NECESARIAS ANTES DE CONTINUAR:"
    info "1. Definir navegador por defecto (Ajustes del Sistema → General)"
    info "2. Loguearse en GitHub en el navegador elegido"
    info "   (Necesario para configuración de Git y GPG en pasos siguientes)"
    echo
    warning "Por favor, realiza estas acciones ahora y luego continúa."
    read -p "Presiona Enter cuando hayas terminado..." < /dev/tty
    echo
}

# ──────────────────────────────────────────────
# 3) Configurar Git
# ──────────────────────────────────────────────
configure_git() {
    info "Configurando Git..."
    ensure_homebrew

    # macOS trae git de Apple; instalamos la versión brew si no hay otra
    if ! command -v git &> /dev/null || git --version | grep -q "Apple"; then
        info "Instalando Git (versión más reciente vía Homebrew)..."
        brew install git
    fi

    local current_name current_email
    current_name=$(git config --global user.name 2>/dev/null || echo "")
    current_email=$(git config --global user.email 2>/dev/null || echo "")

    if [[ -n "$current_name" && -n "$current_email" ]]; then
        info "Git ya está configurado:"
        info "  Nombre: $current_name"
        info "  Email:  $current_email"
        if ! confirm; then return 0; fi
    fi

    read -p "Introduce tu nombre para Git (sugerencia: usuario@lugar): " git_name

    while true; do
        read -p "Introduce tu email para Git: " git_email
        if [[ "$git_email" =~ ^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]]; then
            break
        else
            error "El formato del email '$git_email' no es válido"
            info "Formato esperado: usuario@dominio.com"
            if ! confirm; then
                warning "Configurando con email inválido."
                break
            fi
        fi
    done

    git config --global user.name "$git_name"
    git config --global user.email "$git_email"
    git config --global init.defaultBranch main
    git config --global pull.rebase false
    git config --global core.autocrlf input

    success "Git configurado con nombre: $git_name y email: $git_email"
}

# ──────────────────────────────────────────────
# 5) JDK & graphviz
# ──────────────────────────────────────────────
install_jdk() {
    info "Instalando JDK..."

    # En macOS existe un stub 'java' aunque no haya JDK instalado;
    # verificamos que el comando realmente funcione antes de darlo por instalado
    if command -v java &> /dev/null && java -version &> /dev/null; then
        local java_version
        java_version=$(java -version 2>&1 | head -n 1)
        info "Java ya está instalado: $java_version"
        if ! confirm; then return 0; fi
    fi

    echo "¿Qué JDK prefieres?"
    echo "1) Temurin 17 (recomendado - OpenJDK)"
    echo "2) Temurin 11"
    echo "3) Temurin 21"
    echo "4) OpenJDK (última versión via Homebrew)"
    read -p "Selecciona (1-4): " jdk_choice

    case $jdk_choice in
        1) brew install --cask temurin@17 ;;
        2) brew install --cask temurin@11 ;;
        3) brew install --cask temurin@21 ;;
        4) brew install openjdk ;;
        *) brew install --cask temurin@17 ;;
    esac

    if command -v java &> /dev/null; then
        local java_version
        java_version=$(java -version 2>&1 | head -n 1)
        success "JDK instalado correctamente: $java_version"
    fi
}

install_jdk_and_graphviz() {
    install_jdk
    info "Instalando graphviz..."
    brew install graphviz
    success "graphviz instalado correctamente"
}

# ──────────────────────────────────────────────
# 6) PlantUML
# ──────────────────────────────────────────────
install_plantuml() {
    info "Instalando PlantUML..."

    if command -v plantuml &> /dev/null; then
        success "PlantUML ya está instalado"
        return 0
    fi

    if ! command -v java &> /dev/null; then
        warning "Java no está instalado. PlantUML requiere Java."
        info "Instalando Java automáticamente..."
        install_jdk || { error "No se pudo instalar Java."; return 1; }
    fi

    if ! command -v dot &> /dev/null; then
        warning "Graphviz no está instalado. Instalando automáticamente..."
        brew install graphviz
    fi

    if brew install plantuml; then
        success "PlantUML instalado correctamente desde Homebrew"
        return 0
    fi

    # Método de respaldo: JAR directo
    info "Instalando PlantUML desde JAR oficial..."
    sudo mkdir -p /opt/plantuml
    if sudo curl -L -o /opt/plantuml/plantuml.jar \
        "https://github.com/plantuml/plantuml/releases/download/$PLANTUML_VERSION/plantuml-${PLANTUML_VERSION#v}.jar"; then
        sudo tee /usr/local/bin/plantuml > /dev/null <<'EOF'
#!/bin/bash
java -jar /opt/plantuml/plantuml.jar "$@"
EOF
        sudo chmod +x /usr/local/bin/plantuml
        success "PlantUML instalado desde JAR oficial"
        return 0
    else
        error "No se pudo instalar PlantUML"
        return 1
    fi
}

# ──────────────────────────────────────────────
# 7) Visual Studio Code
# ──────────────────────────────────────────────
install_vscode() {
    info "Instalando Visual Studio Code..."

    if command -v code &> /dev/null || [ -d "/Applications/Visual Studio Code.app" ]; then
        success "Visual Studio Code ya está instalado"
        return 0
    fi

    brew install --cask visual-studio-code
    success "Visual Studio Code instalado correctamente"
}

# ──────────────────────────────────────────────
# 8) Workspace IA: agentes + iTerm2 + bundungun
# ──────────────────────────────────────────────
# Instala un agente publicado en npm. $1: nombre  $2: paquete  $3: orden para ejecutarlo
install_npm_agent() {
    info "Instalando $1..."
    if npm list -g "$2" &> /dev/null; then
        success "$1 ya está instalado"
    elif npm install -g "$2" && npm list -g "$2" &> /dev/null; then
        success "$1 instalado correctamente"
        info "Ejecutar con: $3"
    else
        error "No se pudo instalar $1"
        return 1
    fi
}

# Claude Code va con su instalador nativo: queda en ~/.local/bin y no depende de Node.
# Si ya hay un claude, instalado por el método que sea, no se añade otra copia.
install_claude() {
    info "Instalando Claude Code..."

    if command -v claude &> /dev/null; then
        success "Claude Code ya está instalado"
        return 0
    fi

    if curl -fsSL https://claude.ai/install.sh | bash && command -v claude &> /dev/null; then
        success "Claude Code instalado correctamente"
        info "Ejecutar con: claude"
    else
        error "No se pudo instalar Claude Code"
        return 1
    fi
}

# Mistral Vibe es una herramienta de Python: va con uv, en su propio entorno y sin sudo
install_vibe() {
    info "Instalando Mistral Vibe..."

    if command -v vibe &> /dev/null; then
        success "Mistral Vibe ya está instalado"
        return 0
    fi

    if ! command -v uv &> /dev/null; then
        info "Instalando uv..."
        curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
    fi

    # Con Python 3.13 propio, como en Linux: con el del sistema falla si alguna dependencia
    # aún no está compilada para esa versión
    if uv python install 3.13 && uv tool install --python 3.13 mistral-vibe && command -v vibe &> /dev/null; then
        success "Mistral Vibe instalado correctamente"
        info "Ejecutar con: vibe"
    else
        error "No se pudo instalar Mistral Vibe"
        return 1
    fi
}

install_agents() {
    info "Instalando agentes de IA..."

    # claude, uv y vibe quedan en ~/.local/bin, que en un sistema recién instalado puede no
    # estar en el PATH. nvm se carga después para ver también lo instalado con npm.
    ensure_local_bin_in_path
    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

    local agent_choice
    echo
    info "¿Qué agentes deseas instalar?"
    echo "1) Claude Code"
    echo "2) Mistral Vibe"
    echo "3) OpenCode"
    echo "4) Coding Helper (Z.ai)"
    echo "5) Todos"
    read -p "Selecciona (1-5, o varios separados por comas; Enter = todos): " agent_choice
    [[ -z "$agent_choice" || "$agent_choice" == *5* || "$agent_choice" == *[Tt]odos* ]] && agent_choice="1,2,3,4"

    local failed=0
    if [[ $agent_choice == *1* ]]; then
        install_claude || failed=1
    fi
    if [[ $agent_choice == *2* ]]; then
        install_vibe || failed=1
    fi
    # OpenCode y Coding Helper son paquetes de npm
    if [[ $agent_choice == *[34]* ]] && ! command -v npm &> /dev/null; then
        info "Falta Node.js, necesario para OpenCode y Coding Helper. Instalándolo..."
        if ! install_nodejs; then
            error "Sin Node.js no se pueden instalar OpenCode ni Coding Helper"
            agent_choice="${agent_choice//[34]/}"
            failed=1
        fi
    fi
    if [[ $agent_choice == *3* ]]; then
        install_npm_agent "OpenCode" "opencode-ai" "opencode" || failed=1
    fi
    if [[ $agent_choice == *4* ]]; then
        install_npm_agent "Coding Helper" "@z_ai/coding-helper" "npx @z_ai/coding-helper" || failed=1
    fi

    # Instalar iTerm2 y configurar workspace
    info "Configurando workspace de agentes con iTerm2..."
    if install_iterm2; then
        configure_bundungun_launcher
        success "Workspace IA configurado: iTerm2 + bundungun listo"
    else
        warning "iTerm2 no se instaló correctamente. Los agentes están instalados pero bundungun no estará disponible."
    fi

    if [[ $failed -eq 0 ]]; then
        success "Agentes de IA configurados correctamente"
    else
        warning "Algún agente no se instaló: revisa los errores y repite la opción 8"
        return 1
    fi
}

# Instalar iTerm2
install_iterm2() {
    info "Instalando iTerm2..."
    if [ -d "/Applications/iTerm.app" ]; then
        success "iTerm2 ya está instalado"
        return 0
    fi
    if brew install --cask iterm2; then
        success "iTerm2 instalado correctamente"
        return 0
    else
        error "No se pudo instalar iTerm2"
        return 1
    fi
}

ensure_local_bin_in_path() {
    # En macOS los terminales abren login shells, que cargan .zprofile antes que .zshrc.
    # Escribimos en ambos para garantizar que ~/.local/bin esté siempre en el PATH.
    local path_line='export PATH="$HOME/.local/bin:$PATH"'
    local added=false

    for rc in "$HOME/.zprofile" "$HOME/.zshrc" "$HOME/.bash_profile"; do
        [ -f "$rc" ] || continue
        if ! grep -q '\.local/bin' "$rc"; then
            echo '' >> "$rc"
            echo "$path_line" >> "$rc"
            info "Añadido ~/.local/bin al PATH en $rc"
            added=true
        fi
    done

    # Aplicar en la sesión actual también
    export PATH="$HOME/.local/bin:$PATH"

    [[ "$added" == false ]] && info "~/.local/bin ya estaba en PATH"
}

# Programa de bundungun --debate: el mismo que en Linux
install_bundungun_debate() {
    local destino="$HOME/.local/share/bundungun"
    local origen
    origen="$(dirname "${BASH_SOURCE[0]:-$0}")/../GNU.Linux/bundungun/debate.py"

    mkdir -p "$destino"
    if [ -f "$origen" ]; then
        cp "$origen" "$destino/debate.py.nuevo"
    else
        curl -fsSL "https://raw.githubusercontent.com/mmasias/mmasias/main/docs/GNU.Linux/bundungun/debate.py" -o "$destino/debate.py.nuevo"
    fi

    if ! [ -s "$destino/debate.py.nuevo" ] || ! python3 -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$destino/debate.py.nuevo"; then
        rm -f "$destino/debate.py.nuevo"
        warning "No se pudo instalar bundungun --debate"
        return 0
    fi
    mv "$destino/debate.py.nuevo" "$destino/debate.py"

    command -v pandoc > /dev/null || info "Para abrir las actas en el navegador falta pandoc (es opcional)"
    success "bundungun --debate instalado en $destino"
}

# Lanzador bundungun para macOS (iTerm2 con layout "sabios" vía osascript)
configure_bundungun_launcher() {
    info "Creando lanzador bundungun en ~/.local/bin..."

    local bin_dir="$HOME/.local/bin"
    local launcher="$bin_dir/bundungun"
    mkdir -p "$bin_dir"

    cat > "$launcher" <<'BUNDUNGUN'
#!/bin/bash
# bundungun - abre iTerm2 con el layout "sabios" en la carpeta actual:
# Claude Code a la izquierda; Mistral Vibe y OpenCode a la derecha.

# Abierto desde una sesión de Claude Code, los paneles no deben heredar su entorno
# (CLAUDE_CONFIG_DIR se conserva: elige la cuenta)
if [ -n "$CLAUDECODE" ]; then
    for v in $(compgen -e | grep -E '^(CLAUDECODE$|CLAUDE_CODE_|CLAUDE_PID$|CLAUDE_EFFORT$|AI_AGENT$)'); do unset "$v"; done
    [ "$GIT_EDITOR" = "true" ] && unset GIT_EDITOR
    PATH=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v '/\.claude/rm-guard/' | paste -sd: -)
fi

# --debate ["tema"]: los tres debaten por turnos y tú intervienes
if [ "$1" = "--debate" ]; then
    shift
    exec python3 "$HOME/.local/share/bundungun/debate.py" abrir "$@"
fi

# Ruta entre comillas simples, válida también si contiene espacios o apóstrofos
DIR="'$(pwd | sed "s/'/'\\\\''/g")'"
PREP="cd $DIR; [ -s ~/.nvm/nvm.sh ] && . ~/.nvm/nvm.sh"

osascript - "$PREP; claude" "$PREP; vibe" "$PREP; opencode" >/dev/null <<'APPLESCRIPT'
on run argv
    set wasRunning to application "iTerm" is running
    tell application "iTerm"
        activate
        -- Al arrancar, iTerm2 abre su propia ventana: se aprovecha en vez de crear otra
        if not wasRunning then
            repeat 30 times
                if (count of windows) > 0 then exit repeat
                delay 0.1
            end repeat
        end if
        if not wasRunning and (count of windows) is 1 then
            set W to current window
        else
            set W to (create window with default profile)
        end if
        set zoomed of W to true
        set S1 to current session of current tab of W
        tell S1 to set S2 to (split vertically with default profile)
        tell S2 to set S3 to (split horizontally with default profile)
        tell S1 to write text (item 1 of argv)
        tell S2 to write text (item 2 of argv)
        tell S3 to write text (item 3 of argv)
        tell S1 to select
    end tell
end run
APPLESCRIPT
BUNDUNGUN

    chmod +x "$launcher"
    info "Lanzador bundungun creado en $launcher"

    install_bundungun_debate

    ensure_local_bin_in_path
    success "bundungun disponible en el PATH"
}

# ──────────────────────────────────────────────
# 9) GitHub CLI
# ──────────────────────────────────────────────
install_github_cli() {
    info "Instalando GitHub CLI..."

    if command -v gh &> /dev/null; then
        success "GitHub CLI ya está instalado"
        info "Versión: $(gh --version | head -n 1)"

        if gh auth status &> /dev/null; then
            info "GitHub CLI ya está autenticado"
        else
            info "Configurando autenticación de GitHub CLI..."
            gh auth login
        fi

        if gh extension list | grep -q "github/gh-classroom"; then
            info "Extensión gh-classroom ya está instalada"
        else
            info "Instalando extensión gh-classroom..."
            gh extension install github/gh-classroom
        fi

        return 0
    fi

    brew install gh
    info "Configurando autenticación..."
    gh auth login
    gh extension install github/gh-classroom

    success "GitHub CLI instalado y configurado correctamente"
}

# ──────────────────────────────────────────────
# 10) Configurar firma GPG para Git
# ──────────────────────────────────────────────
configure_gpg() {
    info "Configurando firma GPG para Git..."

    local current_signing_key gpg_sign_enabled git_email
    current_signing_key=$(git config --global user.signingkey 2>/dev/null || echo "")
    gpg_sign_enabled=$(git config --global commit.gpgsign 2>/dev/null || echo "")
    git_email=$(git config --global user.email 2>/dev/null || echo "")

    if [[ -n "$current_signing_key" && "$gpg_sign_enabled" == "true" ]]; then
        success "GPG ya está configurado para Git"
        info "Clave de firma: $current_signing_key"
        return 0
    fi

    # En macOS: gnupg + pinentry-mac (integración nativa con el llavero)
    brew install gnupg pinentry-mac

    info "Se va a generar una nueva clave GPG. Sigue las instrucciones en pantalla."
    info "Recomendaciones:"
    info "1. Seleccionar RSA and RSA (opción por defecto)"
    info "2. Usar 4096 bits"
    info "3. Elegir tiempo de validez (0 = no expira)"
    info "4. Email debe coincidir con el de GitHub"

    if confirm; then
        gpg --full-generate-key

        local key_id
        key_id=$(select_gpg_key_for_email "$git_email")

        if [[ -n "$key_id" ]]; then
            gpg --armor --export "$key_id"

            info "Copia la clave pública mostrada arriba (incluyendo las líneas BEGIN y END)"
            info "Ve a GitHub → Settings → SSH and GPG keys → 'New GPG key' → Pega la clave"
            read -p "Presiona Enter cuando hayas añadido la clave a GitHub..."

            git config --global user.signingkey "$key_id"
            git config --global commit.gpgsign true

            local shell_rc
            shell_rc=$(get_shell_rc_file)
            if ! grep -q "export GPG_TTY" "$shell_rc"; then
                echo "" >> "$shell_rc"
                echo "export GPG_TTY=\$(tty)" >> "$shell_rc"
                info "Se ha añadido 'export GPG_TTY=\$(tty)' a $shell_rc"
            fi

            # pinentry-mac: integración con el llavero de macOS
            set_gpg_agent_option "pinentry-program" "$(brew --prefix)/bin/pinentry-mac"
            set_gpg_agent_option "default-cache-ttl" "34560000"
            set_gpg_agent_option "max-cache-ttl" "34560000"

            gpgconf --kill gpg-agent
            gpgconf --launch gpg-agent

            success "GPG configurado correctamente con la clave $key_id"
        else
            error "No se pudo obtener el ID de la clave GPG"
        fi
    else
        info "Configuración de GPG cancelada"
    fi
}

# ──────────────────────────────────────────────
# 11) Spotify
# ──────────────────────────────────────────────
install_spotify() {
    info "Instalando Spotify..."
    if [ -d "/Applications/Spotify.app" ]; then
        success "Spotify ya está instalado"
        return 0
    fi
    brew install --cask spotify
    success "Spotify instalado correctamente"
}

# ──────────────────────────────────────────────
# 12) VLC
# ──────────────────────────────────────────────
install_vlc() {
    info "Instalando VLC..."
    if [ -d "/Applications/VLC.app" ]; then
        success "VLC ya está instalado"
        return 0
    fi
    brew install --cask vlc
    success "VLC instalado correctamente"
}

# ──────────────────────────────────────────────
# 13) Utilitarios
# ──────────────────────────────────────────────
install_utilities() {
    info "Instalando utilitarios y herramientas de desarrollo..."

    brew install \
        tree \
        htop \
        fastfetch \
        bat \
        fd \
        ripgrep \
        tmux \
        vim \
        eza

    if [ -d "/Applications/UTM.app" ]; then
        success "UTM ya está instalado"
    elif confirm "¿Instalar UTM para máquinas virtuales?"; then
        brew install --cask utm
    fi

    success "Utilitarios instalados correctamente"
}

# ──────────────────────────────────────────────
# 14) oh-my-posh + Nerd Fonts
# ──────────────────────────────────────────────
install_oh_my_posh() {
    info "Instalando oh-my-posh..."

    if ! command -v oh-my-posh &> /dev/null; then
        brew install jandedobbeleer/oh-my-posh/oh-my-posh
    else
        success "oh-my-posh ya está instalado"
    fi

    # Nerd Fonts via Homebrew (la forma correcta en macOS)
    info "Instalando Nerd Fonts (FiraCode y MesloLG)..."

    local firacode_installed=false meslo_installed=false

    if brew list --cask font-fira-code-nerd-font &> /dev/null 2>&1; then
        firacode_installed=true
        info "FiraCode Nerd Font ya está instalada"
    fi

    if brew list --cask font-meslo-lg-nerd-font &> /dev/null 2>&1; then
        meslo_installed=true
        info "MesloLG Nerd Font ya está instalada"
    fi

    [[ "$firacode_installed" == false ]] && brew install --cask font-fira-code-nerd-font
    [[ "$meslo_installed" == false ]]    && brew install --cask font-meslo-lg-nerd-font

    success "Nerd Fonts instaladas correctamente"

    # Configurar tema en el shell
    local shell_rc
    shell_rc=$(get_shell_rc_file)
    local shell_name
    shell_name=$(basename "$SHELL")

    # El tema propio viene con el contexto de los agentes (opción 16)
    local own_theme="$HOME/misRepos/${CONTEXT_REPO#*/}/global/gmay-manuel.omp.json"
    local default_theme="nordtron" theme theme_path
    [ -f "$own_theme" ] && default_theme="gmay-manuel"

    read -p "¿Qué tema de oh-my-posh deseas usar? (por defecto: $default_theme): " theme
    theme=${theme:-$default_theme}

    if [[ "$theme" == "gmay-manuel" && -f "$own_theme" ]]; then
        mkdir -p "$HOME/.poshthemes"
        cp "$own_theme" "$HOME/.poshthemes/"
        theme_path="\$HOME/.poshthemes/gmay-manuel.omp.json"
    else
        theme_path="\$(brew --prefix oh-my-posh)/themes/${theme}.omp.json"
    fi

    local omp_init="eval \"\$(oh-my-posh init ${shell_name} --config ${theme_path})\""

    if grep -q "oh-my-posh init" "$shell_rc"; then
        sed -i '' "s|.*oh-my-posh init.*|${omp_init}|g" "$shell_rc"
    else
        echo "$omp_init" >> "$shell_rc"
    fi

    info "Configuración añadida a $shell_rc con el tema $theme"
    success "oh-my-posh instalado correctamente"
}

# ──────────────────────────────────────────────
# Node.js via nvm
# ──────────────────────────────────────────────
install_nodejs() {
    info "Instalando Node.js vía nvm..."

    if [ -s "$HOME/.nvm/nvm.sh" ]; then
        info "nvm ya está instalado"
        \. "$HOME/.nvm/nvm.sh"
    else
        info "Descargando e instalando nvm..."
        curl -o- "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" | bash

        export NVM_DIR="$HOME/.nvm"
        [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

        if [ -s "$HOME/.nvm/nvm.sh" ]; then
            success "nvm instalado correctamente"
        else
            error "No se pudo instalar nvm"
            return 1
        fi
    fi

    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

    if command -v node &> /dev/null; then
        local node_version
        node_version=$(node --version)
        info "Node.js ya está instalado: $node_version"

        if [[ "${FUNCNAME[1]}" == "install_agents" || \
              "${FUNCNAME[1]}" == "install_utilities" || \
              "${FUNCNAME[1]}" == "install_dependencies" ]]; then
            return 0
        fi

        if ! confirm; then return 0; fi
    fi

    info "Instalando Node.js v$NODE_VERSION..."
    nvm install "$NODE_VERSION"

    if command -v node &> /dev/null; then
        success "Node.js instalado: $(node --version) | npm: $(npm --version)"
    else
        error "No se pudo instalar Node.js"
        return 1
    fi
}

# ──────────────────────────────────────────────
# 15) Carpeta de repositorios
# ──────────────────────────────────────────────
setup_repos_directory() {
    info "Configurando carpeta de repositorios..."

    if [ ! -d "$HOME/misRepos" ]; then
        mkdir -p "$HOME/misRepos"
        success "Carpeta ~/misRepos creada"
    else
        info "Carpeta ~/misRepos ya existe"
    fi

    local shell_rc
    shell_rc=$(get_shell_rc_file)

    if [[ -n "$shell_rc" ]]; then
        if ! grep -q "cd.*misRepos" "$shell_rc"; then
            {
                echo ""
                echo "# Cambiar al directorio de repositorios al abrir terminal"
                echo "if [ \"\$PWD\" = \"\$HOME\" ]; then"
                echo "    cd ~/misRepos 2>/dev/null || true"
                echo "fi"
            } >> "$shell_rc"
            success "Configuración añadida a $shell_rc"
            info "El terminal abrirá en ~/misRepos por defecto"
            info "Para aplicar los cambios: source $shell_rc"
        else
            info "La configuración de directorio por defecto ya existe en $shell_rc"
        fi
    fi

    success "Carpeta de repositorios configurada correctamente"
}

# ──────────────────────────────────────────────
# 16) Contexto de los agentes: clona las asignaturas en ~/misRepos/_ASIGNATURAS
# ──────────────────────────────────────────────
configure_agent_context() {
    info "Configurando el contexto de los agentes ($CONTEXT_REPO)..."

    if ! command -v git &> /dev/null || ! gh auth status --hostname github.com &> /dev/null; then
        warning "Falta Git o iniciar sesión en GitHub: usa las opciones 3 y 9 y repite esta."
        return 1
    fi

    if ! gh repo view "$CONTEXT_REPO" &> /dev/null; then
        warning "Sin acceso a $CONTEXT_REPO (o sin conexión): se omite."
        return 0
    fi

    # git usa la sesión de gh para clonar por https
    gh auth setup-git --hostname github.com || return 1

    local dir="$HOME/misRepos/${CONTEXT_REPO#*/}"
    if [ ! -d "$dir/.git" ]; then
        git clone "https://github.com/$CONTEXT_REPO.git" "$dir" || { error "Falló la clonación de $CONTEXT_REPO"; return 1; }
    elif [ ! -s "$HOME/.claude/machine-id.md" ]; then
        # Repetición en una máquina nueva: la tabla puede haberse editado desde otro equipo
        git -C "$dir" pull --ff-only || warning "No se pudo actualizar $dir: se usa la copia local"
    fi

    # bootstrap.sh toma el nombre de la máquina de una tabla y no lo corrige después.
    # Mismo criterio que su setup-machine.sh: hostname entre comillas invertidas o nombre.
    local host
    host=$(scutil --get LocalHostName 2>/dev/null || hostname -s)
    if [ ! -s "$HOME/.claude/machine-id.md" ] && ! awk -F'|' -v h="$host" '
        /^\| \*\*/ {
            name = $2; gsub(/[* ]/, "", name)
            if (index($0, "`" h "`") || tolower(name) == tolower(h)) { found = 1; exit }
        }
        END { exit !found }' "$dir/global/CLAUDE.md"; then
        warning "El equipo '$host' no figura en la tabla de máquinas de $dir/global/CLAUDE.md."
        info "Conviene añadirlo antes (y, si el nombre es genérico, cambiarlo con la opción 22)."
        if ! confirm "¿Continuar de todos modos?"; then
            info "Añade la máquina a la tabla y repite esta opción."
            return 0
        fi
    fi

    # bootstrap.sh sigue adelante aunque falle un paso: se comprueba el resultado
    bash "$dir/bootstrap.sh"
    if [ -L "$HOME/.claude/CLAUDE.md" ] && [ -e "$HOME/.claude/CLAUDE.md" ]; then
        success "Contexto de los agentes enlazado. Revisa los [WARN] y [ERROR] anteriores, si los hay."
        info "En una terminal nueva, entra en la sesión de la máquina con: laMemoria"
    else
        error "El contexto no quedó enlazado: revisa los errores de bootstrap.sh"
        return 1
    fi
}

# ──────────────────────────────────────────────
# 17) Limpiar sistema
# ──────────────────────────────────────────────
cleanup_system() {
    info "Limpiando sistema..."
    brew cleanup

    local unneeded
    unneeded=$(brew autoremove --dry-run)
    if [ -n "$unneeded" ]; then
        echo "$unneeded"
        warning "Puede haber programas que usas directamente, como ffmpeg o go."
        confirm "¿Quitar esos paquetes?" && brew autoremove
    fi

    echo
    info "¿Deseas limpiar entradas duplicadas en ~/.gnupg/gpg-agent.conf?"
    if [ -t 0 ]; then
        if confirm; then
            cleanup_gpg_agent_conf
        else
            info "Limpieza de configuración GPG omitida"
        fi
    else
        info "Modo no interactivo: omitiendo limpieza de gpg-agent.conf"
    fi

    success "Sistema limpiado"
}

# ──────────────────────────────────────────────
# 18) Quitar bloatware
# ──────────────────────────────────────────────
remove_bloatware() {
    info "En macOS el 'bloatware' son principalmente apps Apple preinstaladas."

    local garageband_installed=false imovie_installed=false
    [ -d "/Applications/GarageBand.app" ] && garageband_installed=true
    [ -d "/Applications/iMovie.app" ]     && imovie_installed=true

    if [[ "$garageband_installed" == false && "$imovie_installed" == false ]]; then
        success "GarageBand e iMovie ya no están instalados"
        return 0
    fi

    echo
    echo "Apps detectadas:"
    [[ "$garageband_installed" == true ]] && echo "  · GarageBand  (~1.8 GB)"
    [[ "$imovie_installed"     == true ]] && echo "  · iMovie      (~3 GB)"
    echo
    echo "¿Qué deseas eliminar?"
    [[ "$garageband_installed" == true ]] && echo "1) GarageBand"
    [[ "$imovie_installed"     == true ]] && echo "2) iMovie"
    [[ "$garageband_installed" == true && "$imovie_installed" == true ]] && echo "3) Ambas"
    echo "4) Ninguna / Omitir"
    read -p "Selecciona: " bloat_choice

    warning "Estas apps pueden reinstalarse desde la App Store si las necesitas después."
    if ! confirm; then
        info "Operación cancelada"
        return 0
    fi

    case $bloat_choice in
        1)
            if [[ "$garageband_installed" == true ]]; then
                sudo rm -rf /Applications/GarageBand.app
                rm -rf ~/Library/Application\ Support/GarageBand
                rm -rf ~/Library/Audio/Apple\ Loops
                success "GarageBand eliminado"
            else
                info "GarageBand no está instalado"
            fi
            ;;
        2)
            if [[ "$imovie_installed" == true ]]; then
                sudo rm -rf /Applications/iMovie.app
                rm -rf ~/Library/Application\ Support/iMovie
                success "iMovie eliminado"
            else
                info "iMovie no está instalado"
            fi
            ;;
        3)
            [[ "$garageband_installed" == true ]] && {
                sudo rm -rf /Applications/GarageBand.app
                rm -rf ~/Library/Application\ Support/GarageBand
                rm -rf ~/Library/Audio/Apple\ Loops
                success "GarageBand eliminado"
            }
            [[ "$imovie_installed" == true ]] && {
                sudo rm -rf /Applications/iMovie.app
                rm -rf ~/Library/Application\ Support/iMovie
                success "iMovie eliminado"
            }
            ;;
        *)
            info "Operación cancelada"
            ;;
    esac
}

# ──────────────────────────────────────────────
# 21) Ratón y capturas de pantalla
# ──────────────────────────────────────────────
configure_mouse() {
    info "Configurando el ratón con LinearMouse..."
    [ -d "/Applications/LinearMouse.app" ] || brew install --cask linearmouse || return 1

    local config="$HOME/.config/linearmouse/linearmouse.json"
    if [ -f "$config" ]; then
        info "LinearMouse ya tiene configuración: no se modifica"
    else
        mkdir -p "$(dirname "$config")"
        cat > "$config" <<'JSON'
{
  "schemes": [
    {
      "if": { "device": { "category": "mouse" } },
      "scrolling": { "reverse": { "vertical": true } }
    }
  ]
}
JSON
    fi

    open -a LinearMouse
    success "La rueda del ratón va al revés que el trackpad"
    info "LinearMouse pide permiso de Accesibilidad. Activa también su inicio al abrir sesión."
}

# macOS guarda la captura o la copia, pero no las dos cosas: la copia la hace un LaunchAgent
configure_screenshots() {
    info "Configurando las capturas: Opción+Mayúsculas+S guarda y copia..."

    local folder="$HOME/Pictures/Capturas"
    local program="$HOME/.local/bin/captura-al-portapapeles"
    local label="local.$USER.captura-al-portapapeles"
    local agent="$HOME/Library/LaunchAgents/$label.plist"
    mkdir -p "$folder" "$HOME/.local/bin" "$HOME/.local/state" "$HOME/Library/LaunchAgents"

    cat > "$program" <<'CAPTURA'
#!/bin/bash
# Copia al portapapeles la captura recién guardada en ~/Pictures/Capturas
dir="$HOME/Pictures/Capturas"
estado="$HOME/.local/state/captura-al-portapapeles.ultima"
f=$(/usr/bin/find "$dir" -maxdepth 1 -type f -name 'Captura de pantalla *.png' -mtime -20s -exec /usr/bin/stat -f '%m %N' {} + | /usr/bin/sort -rn | /usr/bin/head -1 | /usr/bin/cut -d' ' -f2-)
[ -n "$f" ] || exit 0
id=$(/usr/bin/stat -f '%i %m' "$f")
[ "$id" = "$(/bin/cat "$estado" 2>/dev/null)" ] && exit 0
/usr/bin/osascript - "$f" <<'AS' && printf '%s' "$id" > "$estado"
on run argv
  set the clipboard to (read (POSIX file (item 1 of argv)) as «class PNGf»)
end run
AS
CAPTURA
    chmod +x "$program"

    cat > "$agent" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$program</string></array>
<key>WatchPaths</key><array><string>$folder</string></array>
<key>ThrottleInterval</key><integer>1</integer>
<key>EnvironmentVariables</key><dict><key>LANG</key><string>es_ES.UTF-8</string></dict>
</dict></plist>
PLIST

    # El nombre se fija porque el que pone macOS depende del idioma
    defaults write com.apple.screencapture name "Captura de pantalla"
    defaults write com.apple.screencapture location "$folder"
    defaults write com.apple.screencapture style selection
    defaults write com.apple.screencapture target file
    defaults write com.apple.screencapture show-thumbnail -bool false

    # 30 es "guardar una selección como archivo"; 115 y 1, la tecla S; 655360, Opción+Mayúsculas
    defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 30 \
        '<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>115</integer><integer>1</integer><integer>655360</integer></array><key>type</key><string>standard</string></dict></dict>'

    launchctl bootout "gui/$(id -u)/$label" 2> /dev/null
    if launchctl bootstrap "gui/$(id -u)" "$agent"; then
        success "Las capturas se guardan en $folder y se copian al portapapeles"
        info "El atajo funciona después de cerrar sesión y volver a entrar"
    else
        error "No se pudo activar la copia al portapapeles"
        return 1
    fi
}

# ──────────────────────────────────────────────
# 22) Nombre del equipo y acceso remoto
# ──────────────────────────────────────────────
configure_computer_name() {
    local current name
    current=$(scutil --get LocalHostName 2> /dev/null)
    read -p "Nombre del equipo, en minúsculas y sin espacios (Enter = dejar '$current'): " name
    [[ -z "$name" || "$name" == "$current" ]] && return 0

    if ! [[ "$name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
        error "'$name' no vale: solo letras minúsculas, números y guiones"
        return 1
    fi

    if sudo scutil --set ComputerName "$name" \
        && sudo scutil --set LocalHostName "$name" \
        && sudo scutil --set HostName "$name"; then
        success "El equipo se llama $name"
    else
        error "No se pudo cambiar el nombre del equipo"
        return 1
    fi
}

configure_remote_access() {
    info "Con FileVault, tras un reinicio el Mac espera la contraseña. Desde macOS 26 se puede dar por SSH."
    confirm "¿Permitir el acceso por SSH a este equipo?" || return 0

    info "En la ventana que se abre (Ajustes → General → Compartir):"
    info "1. Pulsa la (i) de 'Sesión remota'"
    info "2. En 'Permitir acceso a', elige 'Solo estos usuarios' y deja solo a $USER"
    info "3. Activa 'Sesión remota'"
    open "x-apple.systempreferences:com.apple.Sharing-Settings.extension"
    read -p "Presiona Enter cuando hayas terminado..."

    if nc -z -G 2 localhost 22 &> /dev/null; then
        success "SSH activo: ssh $USER@$(scutil --get LocalHostName).local"
        info "Ensaya un reinicio desde otro equipo antes de depender de esto. El cable de red es más seguro que la wifi."
    else
        warning "SSH sigue apagado"
        return 1
    fi
}

# ──────────────────────────────────────────────
# 20) Verificar estado de instalaciones
# ──────────────────────────────────────────────
check_status() {
    clear
    echo "======================================"
    echo "  ESTADO DE INSTALACIÓN"
    echo "======================================"
    echo "Sistema: macOS $(sw_vers -productVersion) — $ARCH_NAME"
    echo

    check_item() {
        local name="$1" cmd="$2"
        printf "%-40s " "$name:"
        command -v "$cmd" &> /dev/null \
            && echo -e "${GREEN}✓ INSTALADO${NC}" \
            || echo -e "${RED}✗ NO INSTALADO${NC}"
    }

    check_app() {
        local name="$1" app_path="$2"
        printf "%-40s " "$name:"
        [ -d "$app_path" ] \
            && echo -e "${GREEN}✓ INSTALADO${NC}" \
            || echo -e "${RED}✗ NO INSTALADO${NC}"
    }

    check_config() {
        local name="$1" check_cmd="$2"
        printf "%-40s " "$name:"
        eval "$check_cmd" &> /dev/null \
            && echo -e "${GREEN}✓ CONFIGURADO${NC}" \
            || echo -e "${RED}✗ NO CONFIGURADO${NC}"
    }

    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "HERRAMIENTAS BÁSICAS"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "Homebrew"  "brew"
    check_item "curl"      "curl"
    check_item "wget"      "wget"
    check_item "git"       "git"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "CONFIGURACIÓN DE GIT"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_config "Git user.name"    "git config --global user.name"
    check_config "Git user.email"   "git config --global user.email"
    check_config "Git GPG signing"  "git config --global commit.gpgsign | grep -q 'true'"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "NAVEGADORES"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_app "Google Chrome" "/Applications/Google Chrome.app"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "DESARROLLO"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "Java (JDK)"          "java"
    check_item "graphviz"            "dot"
    check_item "PlantUML"            "plantuml"
    check_app  "Visual Studio Code"  "/Applications/Visual Studio Code.app"
    check_item "GitHub CLI"          "gh"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "MULTIMEDIA"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_app "Spotify"   "/Applications/Spotify.app"
    check_app "VLC"       "/Applications/VLC.app"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "UTILIDADES"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "Node.js"    "node"
    check_item "npm"        "npm"
    printf "%-40s " "nvm:"
    [ -s "$HOME/.nvm/nvm.sh" ] \
        && echo -e "${GREEN}✓ INSTALADO${NC}" \
        || echo -e "${RED}✗ NO INSTALADO${NC}"
    check_item "tree"       "tree"
    check_item "htop"       "htop"
    check_item "fastfetch"  "fastfetch"
    check_item "bat"        "bat"
    check_item "ripgrep"    "rg"
    check_item "tmux"       "tmux"
    check_item "vim"        "vim"
    check_item "eza"        "eza"
    printf "%-40s " "bundungun:"
    [ -x "$HOME/.local/bin/bundungun" ] \
        && echo -e "${GREEN}✓ INSTALADO${NC}" \
        || echo -e "${RED}✗ NO INSTALADO${NC}"
    check_app  "iTerm2"     "/Applications/iTerm.app"

    check_app  "UTM"        "/Applications/UTM.app"
    check_app  "LinearMouse" "/Applications/LinearMouse.app"
    check_config "Capturas al portapapeles" "launchctl print gui/$(id -u)/local.$USER.captura-al-portapapeles"
    check_config "Acceso por SSH" "nc -z -G 2 localhost 22"
    check_config "Contexto de los agentes" "test -e ~/.claude/CLAUDE.md"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "PERSONALIZACIÓN"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "oh-my-posh" "oh-my-posh"

    if [[ "$SHELL" == *"zsh"* ]]; then
        check_config "oh-my-posh en .zshrc" "grep -q 'oh-my-posh init' ~/.zshrc"
    elif [[ "$SHELL" == *"bash"* ]]; then
        check_config "oh-my-posh en .bash_profile" "grep -q 'oh-my-posh init' ~/.bash_profile"
    fi

    printf "%-40s " "Carpeta ~/misRepos:"
    [ -d "$HOME/misRepos" ] \
        && echo -e "${GREEN}✓ CREADA${NC}" \
        || echo -e "${RED}✗ NO CREADA${NC}"

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "AGENTES DE IA"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # nvm es una función del shell: hay que cargarla para ver lo instalado con npm
    [ -s "$HOME/.nvm/nvm.sh" ] && \. "$HOME/.nvm/nvm.sh"
    check_item "Claude Code"  "claude"
    check_item "Mistral Vibe" "vibe"
    check_item "OpenCode"     "opencode"

    printf "%-40s " "Coding Helper (Z.ai):"
    npm list -g @z_ai/coding-helper &> /dev/null \
        && echo -e "${GREEN}✓ INSTALADO${NC}" \
        || echo -e "${RED}✗ NO INSTALADO${NC}"

    echo
    echo "======================================"
}

# ──────────────────────────────────────────────
# 1) Todo
# ──────────────────────────────────────────────
install_all() {
    configure_computer_name
    install_dependencies
    configure_git
    install_browsers
    install_jdk_and_graphviz
    install_plantuml
    install_vscode
    install_agents
    install_github_cli
    configure_gpg
    install_spotify
    install_vlc
    install_utilities
    setup_repos_directory
    configure_agent_context
    install_oh_my_posh
    configure_mouse
    configure_screenshots
    configure_remote_access
    remove_bloatware
    cleanup_system
}

# ──────────────────────────────────────────────
# Menú principal
# ──────────────────────────────────────────────
show_menu() {
    clear
    local macos_version
    macos_version=$(sw_vers -productVersion)
    local git_user
    git_user=$(git config --global user.name 2>/dev/null || true)

    local chrome_status="-" code_status="-"
    [ -d "/Applications/Google Chrome.app" ] && chrome_status="Chrome"
    [ -d "/Applications/Visual Studio Code.app" ] && code_status="VSCode"

    local agent_c agent_v agent_o agent_h
    agent_c=$(command -v claude   &> /dev/null && echo "C" || echo "-")
    agent_v=$(command -v vibe     &> /dev/null && echo "V" || echo "-")
    agent_o=$(command -v opencode &> /dev/null && echo "O" || echo "-")
    agent_h=$(npm list -g @z_ai/coding-helper &> /dev/null 2>&1 && echo "H" || echo "-")
    local agents_summary="[$agent_c/$agent_v/$agent_o]/$agent_h"

    local tools_line=""
    [[ -n "$git_user" ]] && tools_line="git: $git_user | "
    tools_line="${tools_line}${chrome_status} | ${code_status} | Agentes: ${agents_summary}"

    echo "SCRIPT DE CONFIGURACIÓN macOS"
    echo "$USER@macOS $macos_version ($ARCH_NAME)"
    echo "$tools_line"
    echo "=============================================="
    echo
    printf "%-45s %s\n" "1)  Todo!" "2)  Dependencias básicas + Homebrew"
    printf "%-45s %s\n" "3)  Configurar Git" "4)  Google Chrome"
    printf "%-45s %s\n" "5)  JDK & graphviz" "6)  PlantUML"
    printf "%-45s %s\n" "7)  Visual Studio Code" "8)  Workspace IA (Agentes + bundungun)"
    printf "%-45s %s\n" "9)  GitHub CLI" "10) Configurar firma GPG"
    printf "%-45s %s\n" "11) Spotify" "12) VLC"
    printf "%-45s %s\n" "13) Utilitarios" "14) oh-my-posh"
    printf "%-45s %s\n" "15) Carpeta repo" "16) Contexto de los agentes"
    printf "%-45s %s\n" "17) Limpiar sistema" "18) Quitar bloatware"
    printf "%-45s %s\n" "19) SysInfo" "20) Ver estado"
    printf "%-45s %s\n" "21) Ratón y capturas" "22) Nombre del equipo y SSH"
    printf "%-45s %s\n" "99) Salir" ""
    echo
    read -p "Ingresa tu opción: " option

    case $option in
        1)  install_all ;;
        2)  install_dependencies ;;
        3)  configure_git ;;
        4)  install_browsers ;;
        5)  install_jdk_and_graphviz ;;
        6)  install_plantuml ;;
        7)  install_vscode ;;
        8)  install_agents ;;
        9)  install_github_cli ;;
        10) configure_gpg ;;
        11) install_spotify ;;
        12) install_vlc ;;
        13) install_utilities ;;
        14) install_oh_my_posh ;;
        15) setup_repos_directory ;;
        16) configure_agent_context ;;
        17) cleanup_system ;;
        18) remove_bloatware ;;
        19)
            echo "Información del sistema:"
            echo "macOS:        $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
            echo "Arquitectura: $ARCH_NAME"
            echo "Kernel:       $(uname -r)"
            echo "Uptime:       $(uptime)"
            echo "CPU:          $(sysctl -n machdep.cpu.brand_string 2>/dev/null || sysctl -n hw.model)"
            echo "Memoria:      $(( $(sysctl -n hw.memsize) / 1024 / 1024 / 1024 )) GB"
            ;;
        20) check_status ;;
        21) configure_mouse; configure_screenshots ;;
        22) configure_computer_name; configure_remote_access ;;
        99)
            echo "¡Gracias por usar el script!"
            exit 0
            ;;
        *)  error "Opción inválida" ;;
    esac

    read -p "Presiona Enter para continuar..."
    show_menu
}

# ──────────────────────────────────────────────
# Punto de entrada principal
# ──────────────────────────────────────────────
main() {
    if [[ $EUID -eq 0 ]]; then
        error "Este script no debe ejecutarse como root directamente."
        info "Usa 'bash $0' como usuario normal."
        exit 1
    fi

    # Verificar que estamos en macOS
    if [[ "$(uname)" != "Darwin" ]]; then
        error "Este script es para macOS. Para Linux, usa setup-linux.sh"
        exit 1
    fi

    detect_arch

    # curl | bash
    if [ ! -t 0 ]; then
        # La entrada es el propio script: las respuestas se leen del terminal
        if ! { : < /dev/tty; } 2> /dev/null; then
            error "La instalación hace preguntas y necesita un terminal."
            exit 1
        fi
        exec < /dev/tty
        info "Ejecutando instalación completa..."
        install_all
        success "¡Instalación completa terminada!"
        exit 0
    fi

    show_menu
}

main
