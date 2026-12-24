#!/bin/bash

# Script de configuración para diferentes distribuciones Linux
# Detecta automáticamente la distribución y ejecuta los comandos correspondientes

# Colores para mensajes
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Versiones de software (constantes para facilitar actualizaciones)
PLANTUML_VERSION="v1.2024.8"
NVM_VERSION="v0.40.3"
NODE_VERSION="24"
NERD_FONTS_VERSION="v3.1.1"

# Preferencias de escritorio
KDE_DESKTOPS=8
KONSOLE_FONT="JetBrainsMono NFM,16,-1,5,600,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0"

# Efectos de KWin puramente visuales. No incluye los que se invocan a propósito y no
# consumen en reposo: zoom, overview, windowview, colorpicker, screenedge, tileseditor...
KDE_EFFECTS_OFF=(wobblywindows blur contrast backgroundcontrast translucency slide scale
    squash magiclamp glide sheet fade fadedesktop maximize fullscreen fadingpopups
    slidingpopups slidingnotifications login logout sessionquit dimscreen blendchanges
    startupfeedback shakecursor windowaperture dialogparent screentransform kscreen)

# Fedora Atomic (Silverblue, Kinoite, Sway Atomic...): el sistema base es de solo
# lectura. Los paquetes se superponen con rpm-ostree y no están disponibles hasta
# reiniciar; las aplicaciones gráficas que lo permiten van por Flatpak.
ATOMIC_PKGS_JAVA=(java-latest-openjdk java-latest-openjdk-devel graphviz)
ATOMIC_PKGS_UTILS=(tree htop fastfetch bat fd-find ripgrep tmux vim-enhanced eza gcc gcc-c++ make)
ATOMIC_PKGS_ALL=(google-chrome-stable code gh terminator plantuml tailscale "${ATOMIC_PKGS_JAVA[@]}" "${ATOMIC_PKGS_UTILS[@]}")
ATOMIC_FLATPAK_UTILS=(com.dosbox_x.DOSBox-X page.codeberg.elly_code.jorts org.kde.kdenlive)
ATOMIC_DEFER=false  # true: agrupar los paquetes en una única transacción final

# Función para mostrar mensajes informativos
info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

# Función para mostrar mensajes de éxito
success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

# Función para mostrar mensajes de error
error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Función para mostrar mensajes de advertencia
warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Función para pausar la ejecución y pedir confirmación
confirm() {
    read -p "¿Deseas continuar? (s/n): " response
    case "$response" in
        [sS]) 
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# Función utilitaria: Obtener archivo RC del shell actual
get_shell_rc_file() {
    local shell_name=$(basename "$SHELL")
    case "$shell_name" in
        bash)
            echo "$HOME/.bashrc"
            ;;
        zsh)
            echo "$HOME/.zshrc"
            ;;
        *)
            echo "$HOME/.profile"
            ;;
    esac
}

# Función utilitaria: Instalar RPM Fusion en Fedora
install_rpmfusion() {
    if [[ "$DISTRO" == "fedora" ]]; then
        if ! rpm -qa | grep -q rpmfusion-free-release; then
            info "Instalando RPM Fusion (free y nonfree)..."
            sudo dnf install -y \
                "https://download1.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm" \
                "https://download1.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm" || true
            success "RPM Fusion instalado"
        else
            info "RPM Fusion ya está instalado"
        fi
    fi
}

# Función utilitaria: Instalar Flatpak y agregar Flathub
ensure_flatpak() {
    if ! command -v flatpak &> /dev/null; then
        info "Instalando Flatpak..."
        case $DISTRO_FAMILY in
            debian)
                sudo apt install -y flatpak
                ;;
            rpm)
                sudo dnf install -y flatpak
                ;;
            atomic)
                atomic_layer flatpak
                ;;
            arch)
                sudo pacman -S --noconfirm flatpak
                ;;
        esac
    fi

    if command -v flatpak &> /dev/null; then
        flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true
        return 0
    else
        return 1
    fi
}

# ¿Está el paquete pedido en el próximo despliegue de rpm-ostree?
atomic_is_queued() {
    rpm-ostree status --json 2>/dev/null |
        jq -e --arg p "$1" '.deployments[0]["requested-packages"] // [] | index($p) != null' > /dev/null
}

# ¿Hay un despliegue preparado que se activará al reiniciar?
atomic_reboot_pending() {
    rpm-ostree status --json 2>/dev/null | jq -e '.deployments[0].booted == false' > /dev/null
}

atomic_reboot_notice() {
    if atomic_reboot_pending; then
        echo
        warning "Hay cambios preparados que NO estarán disponibles hasta reiniciar: systemctl reboot"
    fi
}

# Repositorios de terceros necesarios para los paquetes indicados
atomic_add_repos() {
    local pkg
    for pkg in "$@"; do
        case "$pkg" in
            google-chrome-stable)
                sudo tee /etc/yum.repos.d/google-chrome.repo > /dev/null <<'EOF' || return 1
[google-chrome]
name=google-chrome
baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
EOF
                ;;
            code)
                sudo tee /etc/yum.repos.d/vscode.repo > /dev/null <<'EOF' || return 1
[code]
name=Visual Studio Code
baseurl=https://packages.microsoft.com/yumrepos/vscode
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft.asc
EOF
                ;;
        esac
    done
}

# Superponer paquetes con rpm-ostree en una sola transacción. Omite los que ya están
# (rpm-ostree aborta todo si uno de ellos viene en la imagen base) y los ya preparados.
atomic_layer() {
    local pkg
    local missing=()

    for pkg in "$@"; do
        if ! rpm -q --whatprovides "$pkg" &> /dev/null && ! atomic_is_queued "$pkg"; then
            missing+=("$pkg")
        fi
    done

    if [[ ${#missing[@]} -eq 0 ]]; then
        success "Ya instalado o preparado para el próximo reinicio: $*"
        return 0
    fi

    if [[ "$ATOMIC_DEFER" == true ]]; then
        info "Se instalará al final, junto con el resto: ${missing[*]}"
        return 0
    fi

    info "Superponiendo con rpm-ostree (puede tardar varios minutos): ${missing[*]}"
    if atomic_add_repos "${missing[@]}" && sudo rpm-ostree install -y --idempotent "${missing[@]}"; then
        success "Preparado para el próximo reinicio: ${missing[*]}"
    else
        error "rpm-ostree no pudo preparar: ${missing[*]}"
        return 1
    fi
}

# Instalar aplicaciones desde Flathub
atomic_flatpak() {
    local app
    local failed=0

    if ! sudo flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo; then
        error "No se pudo añadir Flathub"
        return 1
    fi

    for app in "$@"; do
        if flatpak info "$app" &> /dev/null; then
            success "$app ya está instalado"
        elif sudo flatpak install -y flathub "$app"; then
            success "$app instalado correctamente"
        else
            error "No se pudo instalar $app"
            failed=1
        fi
    done

    return $failed
}

# Detectar el tipo de distribución - MEJORADO
detect_distro() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        DISTRO=$ID
        DISTRO_FAMILY=""

        # Determinar la familia de la distribución con casos adicionales
        if [[ "$ID" == "manjaro" || "$ID" == "arch" || "$ID" == "endeavouros" || "$ID_LIKE" == *"arch"* ]]; then
            DISTRO_FAMILY="arch"
        elif [[ "$ID" == "ubuntu" || "$ID" == "debian" || "$ID" == "linuxmint" || "$ID" == "elementary" || "$ID" == "pop" || "$ID" == "zorin" || "$ID_LIKE" == *"debian"* || "$ID_LIKE" == *"ubuntu"* ]]; then
            DISTRO_FAMILY="debian"
        elif [[ "$ID" == "fedora" || "$ID" == "rhel" || "$ID" == "centos" || "$ID" == "rocky" || "$ID" == "almalinux" || "$ID_LIKE" == *"fedora"* || "$ID_LIKE" == *"rhel"* ]]; then
            DISTRO_FAMILY="rpm"
        else
            warning "Distribución '$ID' no reconocida específicamente, intentando detectar gestor de paquetes..."
            # Fallback: detectar por gestor de paquetes disponible
            if command -v apt &> /dev/null; then
                DISTRO_FAMILY="debian"
                info "Detectado gestor apt, asumiendo familia Debian"
            elif command -v dnf &> /dev/null; then
                DISTRO_FAMILY="rpm"
                info "Detectado gestor dnf, asumiendo familia RPM"
            elif command -v yum &> /dev/null; then
                DISTRO_FAMILY="rpm"
                info "Detectado gestor yum, asumiendo familia RPM"
            elif command -v pacman &> /dev/null; then
                DISTRO_FAMILY="arch"
                info "Detectado gestor pacman, asumiendo familia Arch"
            else
                error "No se pudo determinar el gestor de paquetes de la distribución"
                exit 1
            fi
        fi

        # Fedora Atomic comparte ID=fedora, pero no usa dnf. Se exige rpm-ostree para
        # no confundirse dentro de un contenedor (toolbox/distrobox)
        if [[ "$DISTRO_FAMILY" == "rpm" && -e /run/ostree-booted ]] && command -v rpm-ostree &> /dev/null; then
            DISTRO_FAMILY="atomic"
        fi

        success "Distribución detectada: $DISTRO (Familia: $DISTRO_FAMILY)"
    else
        error "No se pudo detectar la distribución"
        exit 1
    fi
}

# Helpers para configuración de GPG idempotente
set_gpg_agent_option() {
    local key="$1"
    local value="$2"
    local file="$HOME/.gnupg/gpg-agent.conf"

    mkdir -p "$HOME/.gnupg"

    if [ -f "$file" ]; then
        sed -i "/^${key}[[:space:]]/d" "$file"
    fi

    echo "${key} ${value}" >> "$file"
}

select_gpg_key_for_email() {
    local email="$1"
    local key_id=""

    if [[ -n "$email" ]]; then
        key_id=$(gpg --list-secret-keys --keyid-format=long --with-colons "$email" 2>/dev/null | awk -F: '/^sec/{print $5; exit}')
    fi

    if [[ -z "$key_id" ]]; then
        key_id=$(gpg --list-secret-keys --keyid-format=long --with-colons 2>/dev/null | awk -F: '/^sec/{print $5; exit}')
    fi

    echo "$key_id"
}

# Instalar dependencias básicas según la distribución - MEJORADO
install_dependencies() {
    info "Instalando dependencias básicas para $DISTRO_FAMILY..."

    case $DISTRO_FAMILY in
        debian)
            # Actualizar primero
            info "Actualizando repositorios..."
            sudo apt update

            # Instalar herramientas básicas (incluyendo curl y gdebi)
            sudo apt install -y curl wget git unzip zip software-properties-common apt-transport-https ca-certificates gnupg lsb-release gdebi-core

            # Verificar si universe está habilitado en Ubuntu
            if [[ "$DISTRO" == "ubuntu" ]]; then
                sudo add-apt-repository universe -y
                sudo apt update
            fi

            success "Dependencias básicas instaladas (incluyendo curl y gdebi)"
            ;;
        rpm)
            info "Actualizando repositorios..."
            sudo dnf check-update || true  # No fallar si no hay actualizaciones

            # Instalar herramientas básicas (incluyendo curl)
            sudo dnf install -y curl wget git unzip zip dnf-plugins-core

            # Habilitar RPM Fusion en Fedora
            install_rpmfusion

            success "Dependencias básicas instaladas (incluyendo curl)"
            ;;
        atomic)
            # curl, wget, git, zip y unzip suelen venir en la imagen base
            atomic_layer curl wget git-core unzip zip || return 1
            atomic_flatpak || return 1
            success "Dependencias básicas disponibles (Flathub habilitado)"
            ;;
        arch)
            info "Actualizando sistema..."
            sudo pacman -Syu --noconfirm

            sudo pacman -S --noconfirm curl wget git unzip zip base-devel

            # Instalar yay si no está instalado
            if ! command -v yay &> /dev/null; then
                info "Instalando yay para acceso a AUR..."
                git clone https://aur.archlinux.org/yay-git.git /tmp/yay-git
                cd /tmp/yay-git
                makepkg -si --noconfirm
                cd - > /dev/null
                rm -rf /tmp/yay-git
                success "yay instalado correctamente"
            else
                info "yay ya está instalado"
            fi

            success "Dependencias básicas instaladas (incluyendo curl)"
            ;;
    esac

    # Node.js es una dependencia básica en 2026
    info "Instalando Node.js (dependencia básica)..."
    install_nodejs
}

# Instalar Google Chrome - MEJORADO
install_chrome() {
    info "Instalando Google Chrome..."

    # Verificar si ya está instalado
    if command -v google-chrome &> /dev/null; then
        success "Google Chrome ya está instalado"
    else
        case $DISTRO_FAMILY in
            debian)
                # Método más robusto
                temp_dir=$(mktemp -d)
                cd "$temp_dir"

                wget -q https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb

                if sudo dpkg -i google-chrome-stable_current_amd64.deb; then
                    success "Google Chrome instalado correctamente"
                else
                    info "Corrigiendo dependencias..."
                    sudo apt install -f -y
                    success "Google Chrome instalado correctamente (con corrección de dependencias)"
                fi

                cd - > /dev/null
                rm -rf "$temp_dir"
                ;;
            rpm)
                # Agregar repositorio
                sudo tee /etc/yum.repos.d/google-chrome.repo > /dev/null <<EOF
[google-chrome]
name=google-chrome
baseurl=http://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
EOF
                sudo dnf install -y google-chrome-stable
                success "Google Chrome instalado correctamente"
                ;;
            atomic)
                atomic_layer google-chrome-stable || return 1
                ;;
            arch)
                yay -S --noconfirm google-chrome
                success "Google Chrome instalado correctamente"
                ;;
        esac
    fi
}

# Instalar Chrome
install_browsers() {
    info "Instalando Google Chrome..."
    install_chrome

    if [[ "$DISTRO_FAMILY" == "atomic" ]] && ! command -v google-chrome &> /dev/null; then
        info "Chrome estará disponible tras reiniciar. Repite entonces esta opción para configurarlo."
        return 0
    fi

    success "Navegador instalado correctamente"

    # Pausa informativa para acciones manuales necesarias
    echo
    info "ACCIONES NECESARIAS ANTES DE CONTINUAR:"
    info "1. Definir navegador por defecto"
    info "2. Loguearse en GitHub en el navegador elegido"
    info "   (Necesario para configuración de Git y GPG en pasos siguientes)"
    echo
    warning "Por favor, realiza estas acciones ahora y luego continúa."
    read -p "Presiona Enter cuando hayas terminado de configurar los navegadores..." < /dev/tty
    echo
}

# Configurar Git - MEJORADO
configure_git() {
    info "Configurando Git..."
    
    # Instalar Git si no está instalado
    if ! command -v git &> /dev/null; then
        case $DISTRO_FAMILY in
            debian)
                sudo apt install -y git
                ;;
            rpm)
                sudo dnf install -y git
                ;;
            atomic)
                atomic_layer git-core
                warning "Git estará disponible tras reiniciar. Repite entonces esta opción."
                return 1
                ;;
            arch)
                sudo pacman -S --noconfirm git
                ;;
        esac
    fi
    
    # Verificar si ya está configurado
    current_name=$(git config --global user.name 2>/dev/null || echo "")
    current_email=$(git config --global user.email 2>/dev/null || echo "")
    
    if [[ -n "$current_name" && -n "$current_email" ]]; then
        info "Git ya está configurado:"
        info "  Nombre: $current_name"
        info "  Email: $current_email"
        
        if ! confirm; then
            return 0
        fi
    fi
    
    # Preguntar por el nombre y email para la configuración
    read -p "Introduce tu nombre para Git (sugerencia: usuario@lugar): " git_name

    # Validar email con oportunidad de corrección
    while true; do
        read -p "Introduce tu email para Git: " git_email

        # Validar email básico
        if [[ "$git_email" =~ ^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]]; then
            break
        else
            error "El formato del email '$git_email' no es válido"
            info "Formato esperado: usuario@dominio.com"

            if ! confirm; then
                warning "Configurando con email inválido. Esto puede causar problemas con Git."
                break
            fi
        fi
    done
    
    git config --global user.name "$git_name"
    git config --global user.email "$git_email"
    
    # Configuraciones adicionales útiles
    git config --global init.defaultBranch main
    git config --global pull.rebase false
    git config --global core.autocrlf input
    
    success "Git configurado con nombre: $git_name y email: $git_email"
}

# Instalar JDK - MEJORADO
install_jdk() {
    info "Instalando JDK..."
    
    # Verificar si ya está instalado
    if command -v java &> /dev/null; then
        java_version=$(java -version 2>&1 | head -n 1)
        info "Java ya está instalado: $java_version"
        
        if ! confirm; then
            return 0
        fi
    fi
    
    case $DISTRO_FAMILY in
        debian)
            # Ofrecer opción entre OpenJDK y Oracle JDK
            echo "¿Qué JDK prefieres?"
            echo "1) OpenJDK 17 (recomendado)"
            echo "2) OpenJDK 11"
            echo "3) OpenJDK 21"
            read -p "Selecciona (1-3): " jdk_choice
            
            case $jdk_choice in
                1) sudo apt install -y openjdk-17-jdk-headless openjdk-17-jdk ;;
                2) sudo apt install -y openjdk-11-jdk-headless openjdk-11-jdk ;;
                3) sudo apt install -y openjdk-21-jdk-headless openjdk-21-jdk ;;
                *) sudo apt install -y openjdk-17-jdk-headless openjdk-17-jdk ;;
            esac
            ;;
        rpm)
            sudo dnf install -y java-latest-openjdk-devel java-latest-openjdk
            ;;
        atomic)
            atomic_layer java-latest-openjdk java-latest-openjdk-devel || return 1
            ;;
        arch)
            sudo pacman -S --noconfirm jdk-openjdk openjdk-doc
            ;;
    esac
    
    # Mostrar versión instalada
    if command -v java &> /dev/null; then
        java_version=$(java -version 2>&1 | head -n 1)
        success "JDK instalado correctamente: $java_version"
    fi
}

# Instalar JDK y graphviz juntos
install_jdk_and_graphviz() {
    # En Fedora Atomic, ambos en una sola transacción
    if [[ "$DISTRO_FAMILY" == "atomic" ]]; then
        atomic_layer "${ATOMIC_PKGS_JAVA[@]}"
        return
    fi

    install_jdk

    info "Instalando graphviz..."

    case $DISTRO_FAMILY in
        debian)
            sudo apt install -y graphviz
            ;;
        rpm)
            sudo dnf install -y graphviz
            ;;
        arch)
            sudo pacman -S --noconfirm graphviz
            ;;
    esac

    success "graphviz instalado correctamente"
}

# Instalar PlantUML
install_plantuml() {
    info "Instalando PlantUML..."

    # Verificar si ya está instalado
    if command -v plantuml &> /dev/null; then
        success "PlantUML ya está instalado"
        return 0
    fi

    # En Fedora Atomic, todo en una transacción (Java no aparece hasta reiniciar)
    if [[ "$DISTRO_FAMILY" == "atomic" ]]; then
        atomic_layer "${ATOMIC_PKGS_JAVA[@]}" plantuml
        return
    fi

    # Verificar dependencias: Java y graphviz
    if ! command -v java &> /dev/null; then
        warning "Java no está instalado. PlantUML requiere Java."
        info "Instalando Java automáticamente..."
        if ! install_jdk; then
            error "No se pudo instalar Java. PlantUML no puede instalarse sin Java."
            return 1
        fi
    fi

    if ! command -v dot &> /dev/null; then
        warning "Graphviz no está instalado. PlantUML requiere graphviz para algunos diagramas."
        info "Instalando graphviz automáticamente..."
        case $DISTRO_FAMILY in
            debian)
                sudo apt install -y graphviz
                ;;
            rpm)
                sudo dnf install -y graphviz
                ;;
            arch)
                sudo pacman -S --noconfirm graphviz
                ;;
        esac
    fi

    case $DISTRO_FAMILY in
        debian)
            # Intentar instalar desde repositorio
            if sudo apt install -y plantuml; then
                success "PlantUML instalado correctamente desde repositorio"
                return 0
            else
                warning "PlantUML no disponible en repositorio, instalando manualmente..."
            fi
            ;;
        rpm)
            # Intentar instalar desde repositorio
            if sudo dnf install -y plantuml; then
                success "PlantUML instalado correctamente desde repositorio"
                return 0
            else
                warning "PlantUML no disponible en repositorio, instalando manualmente..."
            fi
            ;;
        arch)
            # En Arch, PlantUML suele estar disponible
            if sudo pacman -S --noconfirm plantuml; then
                success "PlantUML instalado correctamente desde repositorio"
                return 0
            else
                warning "PlantUML no disponible en repositorio, instalando manualmente..."
            fi
            ;;
    esac

    # Método de respaldo: descargar JAR directamente
    info "Descargando PlantUML JAR..."
    sudo mkdir -p /opt/plantuml

    if sudo curl -L -o /opt/plantuml/plantuml.jar "https://github.com/plantuml/plantuml/releases/download/$PLANTUML_VERSION/plantuml-${PLANTUML_VERSION#v}.jar"; then
        # Crear script wrapper
        sudo tee /usr/local/bin/plantuml > /dev/null <<'EOF'
#!/bin/bash
java -jar /opt/plantuml/plantuml.jar "$@"
EOF
        sudo chmod +x /usr/local/bin/plantuml

        success "PlantUML instalado correctamente desde JAR oficial"
        info "Versión instalada: 1.2024.8"
        info "Ubicación del JAR: /opt/plantuml/plantuml.jar"
        return 0
    else
        error "No se pudo descargar PlantUML"
        info "Puedes instalarlo manualmente desde: https://plantuml.com/download"
        return 1
    fi
}

# Instalar Visual Studio Code - CORREGIDO
install_vscode() {
    info "Instalando Visual Studio Code..."

    # Verificar si ya está instalado
    if command -v code &> /dev/null; then
        success "Visual Studio Code ya está instalado"
        return 0
    fi
    
    case $DISTRO_FAMILY in
        debian)
            # Método 1: Intentar con repositorio oficial de Microsoft
            info "Instalando desde el repositorio oficial de Microsoft..."

            # Agregar clave y repositorio de Microsoft
            if wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > packages.microsoft.gpg; then
                sudo install -o root -g root -m 644 packages.microsoft.gpg /etc/apt/trusted.gpg.d/
                sudo sh -c 'echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/trusted.gpg.d/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" > /etc/apt/sources.list.d/vscode.list'

                # Actualizar e instalar
                if sudo apt update && sudo apt install -y code; then
                    success "Visual Studio Code instalado correctamente desde repositorio oficial"
                    return 0
                else
                    # Limpiar repositorio fallido
                    warning "Falló la instalación desde repositorio oficial. Limpiando archivos de repositorio..."
                    sudo rm -f /etc/apt/sources.list.d/vscode.list
                    sudo rm -f /etc/apt/trusted.gpg.d/packages.microsoft.gpg
                    sudo apt update
                fi
            fi

            # Método 2: Descarga directa como respaldo
            info "Intentando descarga directa..."
            temp_dir=$(mktemp -d)
            cd "$temp_dir"

            if wget -O vscode.deb "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-x64"; then
                if sudo dpkg -i vscode.deb; then
                    success "Visual Studio Code instalado correctamente desde descarga directa"
                    cd - > /dev/null
                    rm -rf "$temp_dir"
                    return 0
                else
                    # Corregir dependencias rotas si es necesario
                    if sudo apt install -f -y; then
                        success "Visual Studio Code instalado correctamente (con corrección de dependencias)"
                        cd - > /dev/null
                        rm -rf "$temp_dir"
                        return 0
                    fi
                fi
            fi

            cd - > /dev/null
            rm -rf "$temp_dir"
            error "No se pudo instalar Visual Studio Code"
            info "Puedes instalarlo manualmente desde: https://code.visualstudio.com/download"
            return 1
            ;;
        rpm)
            sudo rpm --import https://packages.microsoft.com/keys/microsoft.asc
            sudo sh -c 'echo -e "[code]\nname=Visual Studio Code\nbaseurl=https://packages.microsoft.com/yumrepos/vscode\nenabled=1\ngpgcheck=1\ngpgkey=https://packages.microsoft.com/keys/microsoft.asc" > /etc/yum.repos.d/vscode.repo'
            sudo dnf check-update
            sudo dnf install -y code
            ;;
        atomic)
            # RPM y no Flatpak: así ve el Node, el Java y el terminal del sistema
            atomic_layer code
            return
            ;;
        arch)
            yay -S --noconfirm visual-studio-code-bin
            ;;
    esac
    
    success "Visual Studio Code instalado correctamente"
}

# Instalar Spotify - ACTUALIZADO según documentación oficial
install_spotify() {
    info "Instalando Spotify..."

    # Verificar si ya está instalado
    if command -v spotify &> /dev/null; then
        success "Spotify ya está instalado"
        return 0
    fi

    case $DISTRO_FAMILY in
        debian)
            # Intentar con repositorio oficial de Spotify
            info "Instalando desde el repositorio oficial de Spotify..."

            # Agregar clave y repositorio de Spotify (clave actualizada)
            if curl -sS https://download.spotify.com/debian/pubkey_C85668DF69375001.gpg | sudo gpg --dearmor --yes -o /etc/apt/trusted.gpg.d/spotify.gpg; then
                echo "deb https://repository.spotify.com stable non-free" | sudo tee /etc/apt/sources.list.d/spotify.list

                # Actualizar e instalar
                if sudo apt update && sudo apt install -y spotify-client; then
                    success "Spotify instalado correctamente desde repositorio oficial"
                    return 0
                else
                    # Limpiar repositorio fallido
                    warning "Falló la instalación desde repositorio oficial. Limpiando archivos de repositorio..."
                    sudo rm -f /etc/apt/sources.list.d/spotify.list
                    sudo rm -f /etc/apt/trusted.gpg.d/spotify.gpg
                    sudo apt update
                fi
            else
                warning "No se pudo configurar el repositorio oficial de Spotify"
            fi

            # Método de respaldo: snap
            warning "Intentando instalar Spotify desde snap como respaldo..."
            if command -v snap &> /dev/null || sudo apt install -y snapd; then
                if sudo snap install spotify; then
                    success "Spotify instalado correctamente desde snap"
                    return 0
                fi
            fi

            error "No se pudo instalar Spotify desde ningún método"
            info "Puedes instalarlo manualmente desde: https://www.spotify.com/download/linux/"
            return 1
            ;;
        rpm)
            # Método preferido: snap
            info "Instalando Spotify desde snap..."

            # Instalar snapd si no está instalado
            if ! command -v snap &> /dev/null; then
                info "Instalando snapd..."
                sudo dnf install -y snapd

                # Habilitar el servicio snapd en Fedora
                info "Habilitando servicio snapd..."
                sudo systemctl enable --now snapd.socket

                # Crear symlink /snap necesario en Fedora
                if [ ! -e /snap ]; then
                    info "Creando symlink /snap..."
                    sudo ln -s /var/lib/snapd/snap /snap
                fi

                # Esperar a que snapd esté listo
                info "Esperando a que snapd esté listo..."
                sleep 5
            fi

            if sudo snap install spotify; then
                success "Spotify instalado correctamente desde snap"
                return 0
            fi

            error "No se pudo instalar Spotify"
            info "Puedes instalarlo manualmente desde: https://www.spotify.com/download/linux/"
            return 1
            ;;
        atomic)
            atomic_flatpak com.spotify.Client
            return
            ;;
        arch)
            if yay -S --noconfirm spotify; then
                success "Spotify instalado correctamente desde AUR"
                return 0
            else
                error "No se pudo instalar Spotify desde AUR"
                info "Puedes instalarlo manualmente desde: https://www.spotify.com/download/linux/"
                return 1
            fi
            ;;
    esac
}

# Instalar VLC
install_vlc() {
    info "Instalando VLC..."

    case $DISTRO_FAMILY in
        debian)
            sudo apt install -y vlc
            ;;
        rpm)
            # En Fedora, VLC requiere RPM Fusion
            install_rpmfusion
            sudo dnf install -y vlc
            ;;
        atomic)
            atomic_flatpak org.videolan.VLC
            return
            ;;
        arch)
            sudo pacman -S --noconfirm vlc
            ;;
    esac

    success "VLC instalado correctamente"
}

# Instalar agentes de IA (Claude Code, Gemini CLI, Codex) - CONSOLIDADO
install_agents() {
    info "Instalando agentes de IA..."

    # Verificar si Node.js está instalado, si no, instalarlo automáticamente
    if ! command -v npm &> /dev/null; then
        warning "Node.js no está instalado. Es requerido para los agentes de IA."
        info "Instalando Node.js automáticamente..."

        if ! install_nodejs; then
            error "No se pudo instalar Node.js. No se pueden instalar los agentes de IA."
            return 1
        fi
    fi

    # Cargar nvm si está disponible
    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

    # Array con los agentes disponibles
    declare -A agents=(
        ["claude-code"]="@anthropic-ai/claude-code"
        ["gemini-cli"]="@google/gemini-cli"
        ["codex"]="@openai/codex"
        ["qwen-code"]="@qwen-code/qwen-code"
    )

    # Preguntar qué agentes instalar
    echo
    info "¿Qué agentes deseas instalar?"
    echo "1) Claude Code"
    echo "2) Gemini CLI"
    echo "3) Codex"
    echo "4) Qwen Code"
    echo "5) OpenCode AI"
    echo "6) Coding Helper (Z.ai)"
    echo "7) Todos"
    read -p "Selecciona (1-7, o varios separados por comas): " agent_choice

    # Determinar qué instalar
    install_claude=false
    install_gemini=false
    install_codex_agent=false
    install_qwen=false
    install_opencode=false
    install_coding_helper=false

    case $agent_choice in
        *7*|*"todos"*|*"Todos"*)
            install_claude=true
            install_gemini=true
            install_codex_agent=true
            install_qwen=true
            install_opencode=true
            install_coding_helper=true
            ;;
        *)
            [[ $agent_choice == *1* ]] && install_claude=true
            [[ $agent_choice == *2* ]] && install_gemini=true
            [[ $agent_choice == *3* ]] && install_codex_agent=true
            [[ $agent_choice == *4* ]] && install_qwen=true
            [[ $agent_choice == *5* ]] && install_opencode=true
            [[ $agent_choice == *6* ]] && install_coding_helper=true
            ;;
    esac

    # Instalar Claude Code
    if [ "$install_claude" = true ]; then
        info "Instalando Claude Code..."
        if npm list -g @anthropic-ai/claude-code &> /dev/null; then
            success "Claude Code ya está instalado"
        else
            npm install -g @anthropic-ai/claude-code
            if npm list -g @anthropic-ai/claude-code &> /dev/null; then
                success "Claude Code instalado correctamente"
                info "Ejecutar con: claude-code"
            else
                error "No se pudo instalar Claude Code"
            fi
        fi
    fi

    # Instalar Gemini CLI
    if [ "$install_gemini" = true ]; then
        info "Instalando Gemini CLI..."
        if npm list -g @google/gemini-cli &> /dev/null; then
            success "Gemini CLI ya está instalado"
        else
            npm install -g @google/gemini-cli
            if npm list -g @google/gemini-cli &> /dev/null; then
                success "Gemini CLI instalado correctamente"
                info "Ejecutar con: gemini-cli"
            else
                error "No se pudo instalar Gemini CLI"
            fi
        fi
    fi

    # Instalar Codex
    if [ "$install_codex_agent" = true ]; then
        info "Instalando Codex..."
        if npm list -g @openai/codex &> /dev/null; then
            success "Codex ya está instalado"
        else
            npm install -g @openai/codex
            if npm list -g @openai/codex &> /dev/null; then
                success "Codex instalado correctamente"
                info "Ejecutar con: codex"
            else
                error "No se pudo instalar Codex"
            fi
        fi
    fi

    # Instalar Qwen Code
    if [ "$install_qwen" = true ]; then
        info "Instalando Qwen Code..."
        if npm list -g @qwen-code/qwen-code &> /dev/null; then
            success "Qwen Code ya está instalado"
        else
            npm install -g @qwen-code/qwen-code@latest
            if npm list -g @qwen-code/qwen-code &> /dev/null; then
                success "Qwen Code instalado correctamente"
                info "Ejecutar con: qwen-code"
            else
                error "No se pudo instalar Qwen Code"
            fi
        fi
    fi

    # Instalar OpenCode AI
    if [ "$install_opencode" = true ]; then
        info "Instalando OpenCode AI..."
        if npm list -g opencode-ai &> /dev/null; then
            success "OpenCode AI ya está instalado"
        else
            npm install -g opencode-ai
            if npm list -g opencode-ai &> /dev/null; then
                success "OpenCode AI instalado correctamente"
                info "Ejecutar con: opencode"
            else
                error "No se pudo instalar OpenCode AI"
            fi
        fi
    fi

    # Instalar Coding Helper (Z.ai)
    if [ "$install_coding_helper" = true ]; then
        info "Instalando Coding Helper (Z.ai)..."
        if npm list -g @z_ai/coding-helper &> /dev/null; then
            success "Coding Helper ya está instalado"
        else
            npm install -g @z_ai/coding-helper
            if npm list -g @z_ai/coding-helper &> /dev/null; then
                success "Coding Helper instalado correctamente"
                info "Ejecutar con: npx @z_ai/coding-helper"
            else
                error "No se pudo instalar Coding Helper"
            fi
        fi
    fi

    # Instalar y configurar Terminator con layout sabios + bundungun
    info "Configurando workspace de agentes..."

    if install_terminator; then
        # Configurar layout de Terminator con el Consejo de sabios
        configure_terminator_layout

        # Crear lanzador bundungun y asegurar PATH
        configure_bundungun_launcher

        # Crear lanzador corral (Claude + columna de logs CORRAL en vivo)
        configure_corral_launcher

        success "Workspace IA configurado: Terminator + bundungun + corral listos"
    else
        warning "Terminator no se instaló correctamente. Saltando configuración de workspace."
        warning "Los agentes están instalados pero bundungun no estará disponible."
    fi

    success "Agentes de IA configurados correctamente"
}

# Configurar layout y perfil de Terminator
configure_terminator_layout() {
    info "Configurando layout de Terminator..."

    local config_dir="$HOME/.config/terminator"
    local config_file="$config_dir/config"

    mkdir -p "$config_dir"

    if [ -f "$config_file" ]; then
        local ts
        ts=$(date +%s)
        cp -p "$config_file" "$config_file.bak.$ts"
        info "Respaldo creado: $config_file.bak.$ts"
    fi

    cat > "$config_file" <<'EOF'
[global_config]
[keybindings]
[profiles]
  [[default]]
    font = JetBrainsMono Nerd Font Mono SemiBold 15
    use_system_font = False
  [[corral-log]]
    font = JetBrainsMono Nerd Font Mono SemiBold 9
    use_system_font = False
[layouts]
  [[default]]
    [[[window0]]]
      type = Window
      parent = ""
    [[[child1]]]
      type = Terminal
      parent = window0
  [[sabios]]
    [[[child0]]]
      type = Window
      parent = ""
      order = 0
      position = 0:0
      maximised = True
      fullscreen = False
      size = 1920, 1008
    [[[child1]]]
      type = HPaned
      parent = child0
      order = 0
      position = 958
      ratio = 0.5002610966057441
    [[[child2]]]
      type = VPaned
      parent = child1
      order = 0
      position = 605
      ratio = 0.6
    [[[terminal3]]]
      type = Terminal
      parent = child2
      order = 0
      profile = default
      command = 'bash -c "source ~/.nvm/nvm.sh && claude"'
    [[[terminal4]]]
      type = Terminal
      parent = child2
      order = 1
      profile = default
      command = 'bash -c "source ~/.nvm/nvm.sh && gemini"'
    [[[child5]]]
      type = VPaned
      parent = child1
      order = 1
      position = 605
      ratio = 0.6
    [[[terminal6]]]
      type = Terminal
      parent = child5
      order = 0
      profile = default
      command = 'bash -c "source ~/.nvm/nvm.sh && opencode"'
    [[[terminal7]]]
      type = Terminal
      parent = child5
      order = 1
      profile = default
      command = 'bash -c "source ~/.nvm/nvm.sh && qwen"'
  [[corral]]
    [[[child0]]]
      type = Window
      parent = ""
      order = 0
      position = 0:0
      maximised = True
      fullscreen = False
      size = 1920, 1008
    [[[child1]]]
      type = HPaned
      parent = child0
      order = 0
      position = 1100
      ratio = 0.57
    [[[terminal2]]]
      type = Terminal
      parent = child1
      order = 0
      profile = default
      command = 'bash -c "source ~/.nvm/nvm.sh && claude"'
    [[[child3]]]
      type = VPaned
      parent = child1
      order = 1
      position = 252
      ratio = 0.25
    [[[terminal4]]]
      type = Terminal
      parent = child3
      order = 0
      profile = corral-log
      command = 'bash -c "~/.local/bin/corral-tail opencode"'
    [[[child5]]]
      type = VPaned
      parent = child3
      order = 1
      position = 252
      ratio = 0.333
    [[[terminal6]]]
      type = Terminal
      parent = child5
      order = 0
      profile = corral-log
      command = 'bash -c "~/.local/bin/corral-tail kiro"'
    [[[child7]]]
      type = VPaned
      parent = child5
      order = 1
      position = 252
      ratio = 0.5
    [[[terminal8]]]
      type = Terminal
      parent = child7
      order = 0
      profile = corral-log
      command = 'bash -c "~/.local/bin/corral-tail gemini"'
    [[[terminal9]]]
      type = Terminal
      parent = child7
      order = 1
      profile = corral-log
      command = 'bash -c "~/.local/bin/corral-tail ollama"'
[plugins]
EOF

    success "Layout de Terminator aplicado en $config_file"
}

ensure_local_bin_in_path() {
    local shell_rc=""
    if [[ "$SHELL" == *"bash"* ]]; then
        shell_rc="$HOME/.bashrc"
    elif [[ "$SHELL" == *"zsh"* ]]; then
        shell_rc="$HOME/.zshrc"
    fi

    if [[ -n "$shell_rc" ]]; then
        if ! grep -q '\$HOME/.local/bin' "$shell_rc"; then
            echo '' >> "$shell_rc"
            echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$shell_rc"
            info "Añadido ~/.local/bin al PATH en $shell_rc"
        else
            info "~/.local/bin ya está en PATH en $shell_rc"
        fi
    else
        warning "No se pudo determinar el shell para añadir ~/.local/bin al PATH. Hazlo manualmente si es necesario."
    fi
}

configure_bundungun_launcher() {
    info "Creando lanzador bundungun en ~/.local/bin..."

    local bin_dir="$HOME/.local/bin"
    local launcher="$bin_dir/bundungun"

    mkdir -p "$bin_dir"

    cat > "$launcher" <<'EOF'
#!/bin/bash
CURRENT_DIR="$(pwd)"
terminator --working-directory="$CURRENT_DIR" --layout=sabios </dev/null >/dev/null 2>&1 &
TERMINATOR_PID=$!
sleep 2
disown "$TERMINATOR_PID"
EOF

    chmod +x "$launcher"
    info "Lanzador bundungun creado en $launcher"

    ensure_local_bin_in_path
    success "bundungun disponible en el PATH"
}

# Wrapper que sigue el log del job MCP mas reciente de un becario CORRAL.
# Los servidores (~/mcp-servers/<agente>_mcp.py) escriben /tmp/<agente>_job_<id>.log
# por invocacion asincrona; el nombre cambia en cada job, asi que reenganchamos el
# tail cada vez que aparece un log mas reciente.
install_corral_tail_script() {
    local bin_dir="$HOME/.local/bin"
    local script="$bin_dir/corral-tail"

    mkdir -p "$bin_dir"

    cat > "$script" <<'EOF'
#!/bin/bash
agente="$1"
if [ -z "$agente" ]; then
    echo "Uso: corral-tail <gemini|opencode|ollama|kiro>"
    exit 1
fi

if [ ! -f "$HOME/mcp-servers/${agente}_mcp.py" ]; then
    echo "CORRAL no esta desplegado en esta maquina (falta ~/mcp-servers/${agente}_mcp.py)."
    echo "Ver myClaudeContext para el despliegue de los servidores MCP."
    exit 0
fi

echo "== $agente =="
echo "Esperando actividad (job MCP asincrono)..."

current=""
tail_pid=""

cleanup() {
    [ -n "$tail_pid" ] && kill "$tail_pid" 2>/dev/null
    exit 0
}
trap cleanup INT TERM

while true; do
    newest=$(ls -t "/tmp/${agente}_job_"*.log 2>/dev/null | head -1)
    if [ -n "$newest" ] && [ "$newest" != "$current" ]; then
        [ -n "$tail_pid" ] && kill "$tail_pid" 2>/dev/null
        current="$newest"
        echo
        echo "== $agente: $(basename "$current") =="
        tail -F -n 15 "$current" &
        tail_pid=$!
    fi
    sleep 2
done
EOF

    chmod +x "$script"
    info "Script corral-tail creado en $script"
}

configure_corral_launcher() {
    info "Creando lanzador corral en ~/.local/bin..."

    local bin_dir="$HOME/.local/bin"
    local launcher="$bin_dir/corral"

    mkdir -p "$bin_dir"

    install_corral_tail_script

    cat > "$launcher" <<'EOF'
#!/bin/bash
# Por defecto, corral borra los logs de /tmp de los cuatro becarios antes de
# empezar (evita confundir actividad vieja de otra sesion con la de ahora).
# --history : no borra nada, conserva los logs de sesiones anteriores.
# --reset   : ademas de los logs, borra output*.md de cada becario y el estado
#             persistido de jobs -- empezar de cero, sin rastro de nada anterior.
AGENTES="gemini opencode ollama kiro"

DO_CLEAN=true
DO_RESET=false

for arg in "$@"; do
    case "$arg" in
        --history) DO_CLEAN=false ;;
        --reset) DO_RESET=true ;;
    esac
done

if [ "$DO_CLEAN" = true ] || [ "$DO_RESET" = true ]; then
    for a in $AGENTES; do
        rm -f "/tmp/${a}_job_"*.log
    done
fi

if [ "$DO_RESET" = true ]; then
    for a in $AGENTES; do
        rm -f "$HOME/misRepos/corral/$a/output.md" "$HOME/misRepos/corral/$a/output-"*.md
        rm -f "$HOME/.local/share/corral/jobs_$a.json"
    done
fi

CURRENT_DIR="$(pwd)"
terminator --working-directory="$CURRENT_DIR" --layout=corral </dev/null >/dev/null 2>&1 &
TERMINATOR_PID=$!
sleep 2
disown "$TERMINATOR_PID"
EOF

    chmod +x "$launcher"
    info "Lanzador corral creado en $launcher"

    ensure_local_bin_in_path
    success "corral disponible en el PATH"
}

# Corregir el target systemd de ollama.service: debe depender de multi-user.target,
# no de graphical.target/default.target, para sobrevivir a 'systemctl isolate multi-user.target'
configure_ollama_systemd_target() {
    info "Comprobando el target systemd de ollama.service..."

    if ! systemctl list-unit-files ollama.service &> /dev/null; then
        warning "ollama.service no está instalado en este sistema. Omitiendo."
        return 0
    fi

    local current_wanted_by
    current_wanted_by=$(systemctl show ollama.service -p WantedBy --value)

    if [[ "$current_wanted_by" == "multi-user.target" ]]; then
        success "ollama.service ya está enganchado a multi-user.target"
        return 0
    fi

    warning "ollama.service depende de '$current_wanted_by' en vez de multi-user.target"
    info "Esto para Ollama si alguna vez se aísla la sesión a modo texto (systemctl isolate multi-user.target)"

    local unit_path
    unit_path=$(systemctl show ollama.service -p FragmentPath --value)

    if [[ "$unit_path" != /etc/systemd/system/* ]]; then
        info "La unidad viene de un paquete ($unit_path). Copiando a /etc/systemd/system/ para no tocar el original..."
        sudo cp "$unit_path" /etc/systemd/system/ollama.service
        unit_path="/etc/systemd/system/ollama.service"
    fi

    sudo sed -i 's/^WantedBy=.*/WantedBy=multi-user.target/' "$unit_path"

    sudo systemctl disable ollama.service &> /dev/null
    sudo systemctl enable ollama.service
    sudo systemctl daemon-reload

    local new_wanted_by
    new_wanted_by=$(systemctl show ollama.service -p WantedBy --value)

    if [[ "$new_wanted_by" == "multi-user.target" ]]; then
        success "ollama.service reenganchado a multi-user.target: sobrevive a 'systemctl isolate multi-user.target'"
    else
        error "No se pudo verificar el reenganche. Revisar manualmente: systemctl show ollama.service -p WantedBy"
    fi
}

# Crear lanzadores modo-texto / modo-grafico: liberan recursos del escritorio
# (Plasma/kwin/Xwayland/portals/baloo/sddm) dejando activos los servicios de multi-user.target
configure_modo_texto_launcher() {
    info "Creando lanzadores modo-texto / modo-grafico en ~/.local/bin..."

    local bin_dir="$HOME/.local/bin"
    mkdir -p "$bin_dir"

    cat > "$bin_dir/modo-texto" <<'EOF'
#!/bin/bash
echo -en "\e]P7ffb000"
echo -en "\e]PFffb000"
clear
echo "Pasando a modo texto: se detiene el escritorio gráfico y todo lo colgado de graphical.target."
echo "Los servicios enganchados a multi-user.target (p.ej. ollama.service, si está corregido) siguen activos."
exec sudo systemctl isolate multi-user.target
EOF

    cat > "$bin_dir/modo-grafico" <<'EOF'
#!/bin/bash
echo "Volviendo a modo gráfico."
exec sudo systemctl isolate graphical.target
EOF

    chmod +x "$bin_dir/modo-texto" "$bin_dir/modo-grafico"

    ensure_local_bin_in_path
    success "modo-texto y modo-grafico disponibles en el PATH"
}

# Instalar oh-my-posh
install_oh_my_posh() {
    info "Instalando oh-my-posh..."
    
    case $DISTRO_FAMILY in
        arch)
            # Verificar si oh-my-posh ya está instalado en Manjaro
            if command -v oh-my-posh &> /dev/null; then
                success "oh-my-posh ya está instalado en tu sistema Manjaro"
            else
                warning "oh-my-posh no está preinstalado en tu sistema Manjaro. Instalando..."
                sudo wget https://github.com/JanDeDobbeleer/oh-my-posh/releases/latest/download/posh-linux-amd64 -O /usr/local/bin/oh-my-posh
                sudo chmod +x /usr/local/bin/oh-my-posh
            fi
            ;;
        *)
            sudo wget https://github.com/JanDeDobbeleer/oh-my-posh/releases/latest/download/posh-linux-amd64 -O /usr/local/bin/oh-my-posh
            sudo chmod +x /usr/local/bin/oh-my-posh
            ;;
    esac
    
    # Configurar temas para todas las distros
    mkdir -p ~/.poshthemes
    if wget https://github.com/JanDeDobbeleer/oh-my-posh/releases/latest/download/themes.zip -O ~/.poshthemes/themes.zip; then
        unzip -o ~/.poshthemes/themes.zip -d ~/.poshthemes
        chmod u+rw ~/.poshthemes/*.omp.* 2>/dev/null || true
        rm ~/.poshthemes/themes.zip
        success "Temas de oh-my-posh instalados"
    else
        warning "No se pudieron descargar los temas de oh-my-posh"
    fi

    # Verificar e instalar Nerd Fonts (JetBrains Mono, FiraCode y MesloLG)
    mkdir -p ~/.fonts

    # Verificar si las fuentes ya están instaladas
    jetbrainsmono_installed=false
    firacode_installed=false
    meslo_installed=false

    if ls ~/.fonts/*JetBrainsMono* &> /dev/null; then
        jetbrainsmono_installed=true
    fi

    if ls ~/.fonts/*FiraCode* &> /dev/null; then
        firacode_installed=true
    fi

    if ls ~/.fonts/*Meslo* &> /dev/null; then
        meslo_installed=true
    fi

    if [[ "$jetbrainsmono_installed" == true && "$firacode_installed" == true && "$meslo_installed" == true ]]; then
        success "Nerd Fonts (JetBrains Mono, FiraCode y MesloLG) ya están instaladas"
    else
        info "Descargando e instalando Nerd Fonts faltantes..."

        # Crear directorio temporal para descargas
        temp_fonts=$(mktemp -d)
        cd "$temp_fonts"

        # Descargar JetBrains Mono si no está instalado (tipografía monoespaciada por defecto, ver preferencias del usuario)
        if [[ "$jetbrainsmono_installed" == false ]]; then
            info "Descargando JetBrains Mono Nerd Font..."
            wget -q https://github.com/ryanoasis/nerd-fonts/releases/download/$NERD_FONTS_VERSION/JetBrainsMono.zip
            unzip -q JetBrainsMono.zip -d JetBrainsMono/
            cp JetBrainsMono/*.ttf ~/.fonts/ 2>/dev/null || true
        else
            info "JetBrains Mono ya está instalado"
        fi

        # Descargar FiraCode si no está instalado
        if [[ "$firacode_installed" == false ]]; then
            info "Descargando FiraCode Nerd Font..."
            wget -q https://github.com/ryanoasis/nerd-fonts/releases/download/$NERD_FONTS_VERSION/FiraCode.zip
            unzip -q FiraCode.zip -d FiraCode/
            cp FiraCode/*.ttf ~/.fonts/ 2>/dev/null || true
        else
            info "FiraCode ya está instalado"
        fi

        # Descargar MesloLG si no está instalado
        if [[ "$meslo_installed" == false ]]; then
            info "Descargando MesloLG Nerd Font..."
            wget -q https://github.com/ryanoasis/nerd-fonts/releases/download/$NERD_FONTS_VERSION/Meslo.zip
            unzip -q Meslo.zip -d Meslo/
            cp Meslo/*.ttf ~/.fonts/ 2>/dev/null || true
        else
            info "MesloLG ya está instalado"
        fi

        # Volver al directorio anterior y limpiar
        cd - > /dev/null
        rm -rf "$temp_fonts"

        # Reconstruir cache de fuentes solo si se instaló algo nuevo
        if [[ "$jetbrainsmono_installed" == false || "$firacode_installed" == false || "$meslo_installed" == false ]]; then
            info "Reconstruyendo cache de fuentes..."
            fc-cache -fv > /dev/null 2>&1
        fi

        success "Nerd Fonts instaladas correctamente"
    fi
    
    # Determinar qué shell está usando el usuario
    SHELL_RC=$(get_shell_rc_file)
    
    if [[ -n "$SHELL_RC" ]]; then
        # Preguntar por el tema
        read -p "¿Qué tema de oh-my-posh deseas usar? (por defecto: nordtron): " theme
        theme=${theme:-nordtron}
        
        # Obtener nombre del shell
        shell_name=$(basename "$SHELL" | tr -d '\n')

        # Verificar si ya existe la configuración
        if grep -q "oh-my-posh init" "$SHELL_RC"; then
            # Actualizar la configuración existente
            sed -i "s|oh-my-posh init .* --config .*|oh-my-posh init $shell_name --config $HOME/.poshthemes/$theme.omp.json|g" "$SHELL_RC"
        else
            # Añadir configuración
            echo "eval \"\$(oh-my-posh init $shell_name --config $HOME/.poshthemes/$theme.omp.json)\"" >> "$SHELL_RC"
        fi
        
        info "Configuración añadida a $SHELL_RC con el tema $theme"
        info "Las fuentes Nerd Font (JetBrains Mono, FiraCode y MesloLG) ya han sido instaladas automáticamente"
        info "Si deseas usar otras fuentes Nerd Font, visita: https://www.nerdfonts.com/"
    else
        warning "No se pudo determinar el shell que estás usando. Por favor, configura oh-my-posh manualmente."
    fi
    
    success "oh-my-posh instalado correctamente"
}

# Escritorios virtuales y atajos en KDE Plasma:
#   Meta+1..8 va al escritorio N; Meta+Shift+1..8 envía allí la ventana activa.
# Los atajos se escriben en kglobalshortcutsrc y se activan al volver a iniciar sesión:
# en Wayland viven dentro de kwin y no se recargan de forma fiable en caliente.
configure_kde_desktops() {
    if [[ "$(detect_desktop_environment)" != "kde" ]] || ! command -v kwriteconfig6 &> /dev/null; then
        info "Escritorios virtuales: solo se configuran en KDE Plasma 6. Omitiendo."
        return 0
    fi

    info "Configurando $KDE_DESKTOPS escritorios virtuales..."

    local kwin=(org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager)
    local count i
    count=$(busctl --user get-property "${kwin[@]}" count 2>/dev/null | awk '{print $2}')
    if [[ -z "$count" ]]; then
        error "KWin no responde. Ejecuta esta opción desde una sesión de Plasma."
        return 1
    fi
    for ((i = count + 1; i <= KDE_DESKTOPS; i++)); do
        busctl --user call "${kwin[@]}" createDesktop us $((i - 1)) "Escritorio $i" > /dev/null || return 1
    done

    local file="$HOME/.config/kglobalshortcutsrc"
    local before=""
    if [ -f "$file" ]; then
        before=$(cksum < "$file")
        cp -p "$file" "$file.tmp-setup"
    fi

    for ((i = 1; i <= KDE_DESKTOPS; i++)); do
        # Meta+N está asignado de fábrica a la barra de tareas
        set_kde_shortcut plasmashell "activate task manager entry $i" "none"
        set_kde_shortcut kwin "Switch to Desktop $i" "Meta+$i"
        set_kde_shortcut kwin "Window to Desktop $i" "Meta+Shift+$i"
    done

    if [[ -n "$before" && "$before" != "$(cksum < "$file")" ]]; then
        mv "$file.tmp-setup" "$file.bak-$(date +%Y%m%d-%H%M%S)"
        warning "Atajos escritos. Cierra la sesión y vuelve a entrar para activarlos."
    else
        rm -f "$file.tmp-setup"
    fi
    success "$KDE_DESKTOPS escritorios virtuales configurados"
}

# Cambia el atajo activo de una acción y conserva su valor por defecto y su descripción.
# Cada entrada tiene la forma: activo,por defecto,descripción
set_kde_shortcut() {
    local group="$1" action="$2" shortcut="$3"
    local current default description
    current=$(kreadconfig6 --file kglobalshortcutsrc --group "$group" --key "$action")
    default=$(printf '%s' "$current" | cut -d, -f2)
    description=$(printf '%s' "$current" | cut -d, -f3-)
    [[ "$current" == "$shortcut,"* ]] && return 0
    kwriteconfig6 --file kglobalshortcutsrc --group "$group" --key "$action" \
        "$shortcut,${default:-none},${description:-$action}"
}

# Quita efectos y animaciones de Plasma. Guarda copia de cada fichero que cambia:
# para deshacerlo, restaurar las copias .bak-<fecha> y volver a iniciar sesión.
disable_kde_effects() {
    if [[ "$(detect_desktop_environment)" != "kde" ]] || ! command -v kwriteconfig6 &> /dev/null; then
        info "Efectos: solo se configuran en KDE Plasma 6. Omitiendo."
        return 0
    fi

    info "Desactivando efectos y animaciones de Plasma..."
    local stamp effect
    stamp=$(date +%Y%m%d-%H%M%S)

    # KWin activa algunos efectos sin que figuren en kwinrc: se escriben todos
    for effect in "${KDE_EFFECTS_OFF[@]}"; do
        set_kde_option "$stamp" kwinrc Plugins "${effect}Enabled" false
        # Reconfigurar KWin no descarga lo ya cargado: hay que pedirlo efecto a efecto
        busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects unloadEffect s "$effect" &> /dev/null || true
    done

    set_kde_option "$stamp" kdeglobals KDE AnimationDurationFactor 0
    set_kde_option "$stamp" ksplashrc KSplash Engine none
    set_kde_option "$stamp" ksplashrc KSplash Theme None
    set_kde_option "$stamp" klaunchrc FeedbackStyle BusyCursor false
    set_kde_option "$stamp" klaunchrc FeedbackStyle TaskbarButton false

    success "Efectos y animaciones desactivados. Lo que siga animado cambiará al volver a iniciar sesión."
}

# Escribe una opción solo si cambia, con copia previa del fichero (una por ejecución)
set_kde_option() {
    local stamp="$1" file="$2" group="$3" key="$4" value="$5"
    local path="$HOME/.config/$file"
    [[ "$(kreadconfig6 --file "$file" --group "$group" --key "$key")" == "$value" ]] && return 0
    if [[ ! -f "$path.bak-$stamp" ]]; then
        # Si el fichero aún no existe, la copia queda vacía: ese era su estado
        if [[ -f "$path" ]]; then cp -p "$path" "$path.bak-$stamp"; else : > "$path.bak-$stamp"; fi
    fi
    kwriteconfig6 --notify --file "$file" --group "$group" --key "$key" "$value"
}

# Meta+Shift+S selecciona una región, captura al soltar el ratón y copia la imagen al
# portapapeles. El atajo venía de fábrica en "Iniciar Spectacle", que se queda con Impr Pant.
configure_spectacle() {
    if [[ "$(detect_desktop_environment)" != "kde" ]] || ! command -v kwriteconfig6 &> /dev/null \
        || ! command -v spectacle &> /dev/null; then
        info "Spectacle: solo se configura en KDE Plasma 6 y si está instalado. Omitiendo."
        return 0
    fi

    local stamp
    stamp=$(date +%Y%m%d-%H%M%S)
    set_kde_option "$stamp" spectaclerc General clipboardGroup PostScreenshotCopyImage
    set_kde_option "$stamp" spectaclerc General useReleaseToCapture true

    # Los atajos de aplicaciones van en un grupo anidado y solo guardan las teclas,
    # separadas por tabuladores. Se conservan las que no sean Meta+Shift+S.
    local file="$HOME/.config/kglobalshortcutsrc"
    local group=(--file kglobalshortcutsrc --group services --group org.kde.spectacle.desktop)
    local keys="Meta+Shift+S" tab=$'\t'
    local region launch new_region new_launch
    region=$(kreadconfig6 "${group[@]}" --key RectangularRegionScreenShot)
    launch=$(kreadconfig6 "${group[@]}" --key _launch)

    new_region="$region"
    if [[ -z "$region" || "$region" == "none" ]]; then
        new_region="$keys"
    elif [[ "$tab$region$tab" != *"$tab$keys$tab"* ]]; then
        new_region="$region$tab$keys"
    fi
    new_launch="$tab${launch:-Print}$tab"
    new_launch="${new_launch/"$tab$keys$tab"/$tab}"
    new_launch="${new_launch#"$tab"}"
    new_launch="${new_launch%"$tab"}"
    new_launch="${new_launch:-none}"

    if [[ "$region" != "$new_region" || "$launch" != "$new_launch" ]]; then
        if [[ -f "$file" && ! -f "$file.bak-$stamp" ]]; then cp -p "$file" "$file.bak-$stamp"; fi
        kwriteconfig6 "${group[@]}" --key _launch "$new_launch"
        kwriteconfig6 "${group[@]}" --key RectangularRegionScreenShot "$new_region"
        warning "Atajo de Spectacle escrito. Cierra la sesión y vuelve a entrar para activarlo."
    fi
    success "Spectacle: Meta+Shift+S copia una región al portapapeles"
}

# Perfil de Konsole con la fuente estándar. Si ya hay un perfil por defecto, solo
# cambia su fuente. Se usa el nombre corto de la familia, que el selector no muestra.
configure_konsole() {
    if ! command -v konsole &> /dev/null || ! command -v kwriteconfig6 &> /dev/null; then
        info "Konsole no está instalado. Omitiendo."
        return 0
    fi

    if ! fc-list | grep -q "JetBrainsMono NFM"; then
        warning "Falta JetBrainsMono Nerd Font: instala antes oh-my-posh (opción 14)."
        return 1
    fi

    local dir="$HOME/.local/share/konsole"
    local profile
    profile=$(kreadconfig6 --file konsolerc --group "Desktop Entry" --key DefaultProfile)
    mkdir -p "$dir"

    if [[ -z "$profile" || ! -f "$dir/$profile" ]]; then
        profile="${USER^}.profile"
        if [ ! -f "$dir/$profile" ]; then
            kwriteconfig6 --file "$dir/$profile" --group General --key Name "${USER^}"
            kwriteconfig6 --file "$dir/$profile" --group General --key Parent "FALLBACK/"
        fi
        kwriteconfig6 --file konsolerc --group "Desktop Entry" --key DefaultProfile "$profile"
    fi

    kwriteconfig6 --file "$dir/$profile" --group Appearance --key Font "$KONSOLE_FONT"
    success "Perfil de Konsole '${profile%.profile}' configurado. Se aplica en las ventanas nuevas."
}

install_tailscale() {
    info "Instalando Tailscale..."

    if ! command -v tailscale &> /dev/null; then
        case $DISTRO_FAMILY in
            debian)
                curl -fsSL https://tailscale.com/install.sh | sh || return 1
                ;;
            rpm)
                if [[ "$DISTRO" == "fedora" ]]; then
                    sudo dnf install -y tailscale || return 1
                else
                    curl -fsSL https://tailscale.com/install.sh | sh || return 1
                fi
                ;;
            atomic)
                atomic_layer tailscale || return 1
                ;;
            arch)
                sudo pacman -S --noconfirm tailscale || return 1
                ;;
        esac
    fi

    if ! command -v tailscale &> /dev/null; then
        info "Tailscale estará disponible tras reiniciar. Después: sudo systemctl enable --now tailscaled && sudo tailscale up"
        return 0
    fi

    sudo systemctl enable --now tailscaled || return 1
    success "Tailscale instalado"
    if ! tailscale status &> /dev/null; then
        info "Falta iniciar sesión: sudo tailscale up"
    fi
}

# Fedora puede traer un java de otra versión como dependencia y darle prioridad:
# java y javac deben salir del mismo JDK.
align_java_version() {
    [[ "$DISTRO_FAMILY" == "rpm" ]] || return 0
    command -v javac &> /dev/null || return 0

    local jdk_java
    jdk_java="$(dirname "$(readlink -f "$(command -v javac)")")/java"
    [[ "$(readlink -f "$(command -v java)")" == "$jdk_java" ]] && return 0

    if sudo alternatives --set java "$jdk_java"; then
        success "java y javac usan el mismo JDK"
    else
        warning "java y javac son de versiones distintas. Corrígelo con: sudo alternatives --config java"
    fi
}

# Secure Boot rechaza los módulos de VirtualBox hasta registrar la clave local de akmods.
check_virtualbox_secure_boot() {
    [[ "$DISTRO_FAMILY" == "rpm" ]] || return 0
    rpm -q akmod-VirtualBox &> /dev/null || return 0
    mokutil --sb-state 2>/dev/null | grep -q "enabled" || return 0

    local cert="/etc/pki/akmods/certs/public_key.der"
    sudo test -f "$cert" || return 0
    sudo mokutil --test-key "$cert" 2>/dev/null | grep -q "already enrolled" && return 0

    warning "Secure Boot está activo: VirtualBox no funcionará hasta registrar su clave."
    info "1. sudo mokutil --import $cert   (inventa una contraseña de un solo uso)"
    info "2. Reinicia y, en la pantalla azul: Enroll MOK -> Continue -> Yes"
}

# Un kernel sin initramfs no arranca (visto en Fedora 45 tras una instalación completa).
check_kernel_initramfs() {
    [[ "$DISTRO_FAMILY" == "rpm" ]] || return 0
    command -v dracut &> /dev/null || return 0

    local image version
    local status=0
    for image in /boot/vmlinuz-*; do
        version="${image#/boot/vmlinuz-}"
        [[ -e "$image" && "$version" != 0-rescue-* ]] || continue
        if [ ! -f "/boot/initramfs-$version.img" ]; then
            error "El kernel $version no tiene initramfs. NO reinicies sin ejecutar:"
            info "sudo dnf reinstall kernel-core-$version"
            status=1
        fi
    done
    [[ $status -eq 0 ]] && success "Todos los kernels instalados tienen initramfs"
    return $status
}

# Lo que esta instalación no puede hacer sola
finish_installation() {
    align_java_version
    check_virtualbox_secure_boot
    check_kernel_initramfs
}

# Instalar Node.js via nvm
install_nodejs() {
    info "Instalando Node.js vía nvm..."

    # Verificar si nvm ya está instalado
    if [ -s "$HOME/.nvm/nvm.sh" ]; then
        info "nvm ya está instalado"
        # Cargar nvm
        \. "$HOME/.nvm/nvm.sh"
    else
        # Descargar e instalar nvm
        info "Descargando e instalando nvm..."
        curl -o- "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" | bash

        # Cargar nvm para usarlo inmediatamente
        export NVM_DIR="$HOME/.nvm"
        [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

        if [ -s "$HOME/.nvm/nvm.sh" ]; then
            success "nvm instalado correctamente"
        else
            error "No se pudo instalar nvm"
            return 1
        fi
    fi

    # Cargar nvm
    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

    # Verificar si Node.js 24 ya está instalado
    if command -v node &> /dev/null; then
        node_version=$(node --version)
        info "Node.js ya está instalado: $node_version"

        # Si se llama desde otra función (agents o utilities), no preguntar, solo retornar
        if [[ "${FUNCNAME[1]}" == "install_agents" || "${FUNCNAME[1]}" == "install_utilities" ]]; then
            return 0
        fi

        # Si se llama directamente desde el menú, preguntar si quiere reinstalar
        if ! confirm; then
            return 0
        fi
    fi

    # Instalar Node.js
    info "Descargando e instalando Node.js v$NODE_VERSION..."
    nvm install "$NODE_VERSION"

    # Verificar instalación
    if command -v node &> /dev/null; then
        node_version=$(node --version)
        npm_version=$(npm --version)
        success "Node.js instalado correctamente: $node_version"
        info "npm versión: $npm_version"
    else
        error "No se pudo instalar Node.js"
        return 1
    fi
}

# Instalar Terminator
install_terminator() {
    info "Instalando Terminator..."

    # Verificar si ya está instalado
    if command -v terminator &> /dev/null; then
        success "Terminator ya está instalado"
        return 0
    fi

    case $DISTRO_FAMILY in
        debian)
            if sudo apt install -y terminator; then
                success "Terminator instalado correctamente"
            else
                error "No se pudo instalar Terminator"
                return 1
            fi
            ;;
        rpm)
            if sudo dnf install -y terminator; then
                success "Terminator instalado correctamente"
            else
                error "No se pudo instalar Terminator"
                return 1
            fi
            ;;
        atomic)
            # Layout y lanzadores se pueden dejar listos antes de reiniciar
            atomic_layer terminator
            return
            ;;
        arch)
            if sudo pacman -S --noconfirm terminator; then
                success "Terminator instalado correctamente"
            else
                error "No se pudo instalar Terminator"
                return 1
            fi
            ;;
    esac

    # Verificar instalación
    if command -v terminator &> /dev/null; then
        success "Terminator está disponible y listo para usar"
        return 0
    else
        error "Terminator no está disponible después de la instalación"
        return 1
    fi
}

# Instalar utilitarios adicionales y herramientas de desarrollo
install_utilities() {
    info "Instalando utilitarios y herramientas de desarrollo..."

    case $DISTRO_FAMILY in
        debian)
            # Herramientas de sistema básicas
            sudo apt install -y \
                tree \
                htop \
                bat \
                fd-find \
                ripgrep \
                tmux \
                vim \
                build-essential

            # fastfetch sustituye a neofetch (abandonado); en versiones antiguas solo está este
            sudo apt install -y fastfetch || sudo apt install -y neofetch || warning "fastfetch no disponible"

            # eza no está en los repositorios estándar de debian
            if ! command -v eza &> /dev/null; then
                warning "eza no está disponible en los repositorios estándar. Instalando mediante cargo..."
                sudo apt install -y cargo
                cargo install eza
            fi

            # Instalar DOSBox-X
            info "Instalando DOSBox-X..."
            if ! command -v dosbox-x &> /dev/null; then
                if command -v flatpak &> /dev/null || sudo apt install -y flatpak; then
                    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true
                    flatpak install -y flathub com.dosbox_x.DOSBox-X || warning "DOSBox-X no disponible en Flathub"
                fi
            else
                info "DOSBox-X ya está instalado"
            fi

            # Instalar Jorts (notas adhesivas)
            if ! command -v jorts &> /dev/null; then
                info "Instalando Jorts..."
                if command -v flatpak &> /dev/null || sudo apt install -y flatpak; then
                    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true
                    flatpak install -y flathub page.codeberg.elly_code.jorts || info "Jorts no disponible en Flathub"
                fi
            fi

            # Instalar KDEnLive
            info "Instalando KDEnLive..."
            sudo apt install -y kdenlive

            # Instalar VirtualBox
            info "Instalando VirtualBox..."
            sudo apt install -y virtualbox virtualbox-ext-pack || sudo apt install -y virtualbox
            ;;
        rpm)
            # Herramientas de sistema básicas
            sudo dnf install -y \
                tree \
                htop \
                bat \
                fd-find \
                ripgrep \
                tmux \
                vim \
                gcc \
                gcc-c++ \
                make

            # fastfetch sustituye a neofetch (abandonado y retirado de Fedora)
            sudo dnf install -y fastfetch || warning "fastfetch no disponible"

            # eza puede requerir EPEL
            if ! sudo dnf install -y eza 2>/dev/null; then
                warning "eza no está disponible en los repositorios estándar. Instalando mediante cargo..."
                sudo dnf install -y cargo
                cargo install eza
            fi

            # Instalar DOSBox-X
            info "Instalando DOSBox-X..."
            if ! command -v dosbox-x &> /dev/null; then
                if command -v flatpak &> /dev/null || sudo dnf install -y flatpak; then
                    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true
                    flatpak install -y flathub com.dosbox_x.DOSBox-X || warning "DOSBox-X no disponible en Flathub"
                fi
            else
                info "DOSBox-X ya está instalado"
            fi

            # Instalar Jorts
            if ! command -v jorts &> /dev/null; then
                info "Instalando Jorts..."
                if command -v flatpak &> /dev/null || sudo dnf install -y flatpak; then
                    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true
                    flatpak install -y flathub page.codeberg.elly_code.jorts || info "Jorts no disponible en Flathub"
                fi
            fi

            # Instalar KDEnLive
            info "Instalando KDEnLive..."
            sudo dnf install -y kdenlive

            # Instalar VirtualBox
            info "Instalando VirtualBox..."
            # VirtualBox requiere RPM Fusion en Fedora
            install_rpmfusion
            if [[ "$DISTRO" == "fedora" ]]; then
                # Instalar VirtualBox y los módulos del kernel
                sudo dnf install -y VirtualBox kernel-devel kernel-headers
                # Agregar el usuario al grupo vboxusers
                sudo usermod -aG vboxusers "$USER" || true
                info "NOTA: Debes reiniciar la sesión para que los cambios del grupo vboxusers tengan efecto"
            else
                # Para otras distribuciones RPM (RHEL, CentOS, etc.)
                sudo dnf install -y VirtualBox
            fi
            ;;
        atomic)
            local utils_ok=true
            atomic_layer "${ATOMIC_PKGS_UTILS[@]}" || utils_ok=false
            atomic_flatpak "${ATOMIC_FLATPAK_UTILS[@]}" || utils_ok=false

            # VirtualBox necesita módulos del kernel, problemáticos en un sistema inmutable
            info "VirtualBox se omite en Fedora Atomic. Alternativa: flatpak install flathub org.gnome.Boxes"

            if [[ "$utils_ok" == false ]]; then
                error "Algunos utilitarios no se pudieron instalar"
                return 1
            fi
            ;;
        arch)
            # Herramientas de sistema básicas
            sudo pacman -S --noconfirm \
                tree \
                htop \
                fastfetch \
                bat \
                fd \
                ripgrep \
                tmux \
                vim \
                base-devel

            # eza podría estar en los repositorios oficiales o en AUR
            if ! sudo pacman -S --noconfirm eza 2>/dev/null; then
                yay -S --noconfirm eza
            fi

            # Instalar DOSBox-X
            info "Instalando DOSBox-X..."
            if ! command -v dosbox-x &> /dev/null; then
                yay -S --noconfirm dosbox-x || warning "DOSBox-X no disponible en AUR"
            else
                info "DOSBox-X ya está instalado"
            fi

            # Instalar Jorts
            if ! command -v jorts &> /dev/null; then
                info "Instalando Jorts..."
                if ensure_flatpak; then
                    flatpak install -y flathub page.codeberg.elly_code.jorts || info "Jorts no disponible en Flathub"
                fi
            fi

            # Instalar KDEnLive
            info "Instalando KDEnLive..."
            sudo pacman -S --noconfirm kdenlive

            # Instalar VirtualBox
            info "Instalando VirtualBox..."
            sudo pacman -S --noconfirm virtualbox virtualbox-host-modules-arch
            ;;
    esac

    # Node.js ya se instala en dependencias básicas
    success "Utilitarios y herramientas instalados correctamente"
}

# Instalar GitHub CLI
install_github_cli() {
    info "Instalando GitHub CLI..."

    # Verificar si ya está instalado
    if command -v gh &> /dev/null; then
        success "GitHub CLI ya está instalado"
        gh_version=$(gh --version | head -n 1)
        info "Versión: $gh_version"

        # Verificar si ya está autenticado
        if gh auth status &> /dev/null; then
            info "GitHub CLI ya está autenticado"
        else
            info "Configurando autenticación de GitHub CLI..."
            gh auth login
        fi

        # Verificar si ya tiene la extensión classroom
        if gh extension list | grep -q "github/gh-classroom"; then
            info "Extensión gh-classroom ya está instalada"
        else
            info "Instalando extensión gh-classroom..."
            gh extension install github/gh-classroom
        fi

        return 0
    fi

    case $DISTRO_FAMILY in
        debian)
            sudo apt install -y gh
            ;;
        rpm)
            # Agregar repositorio oficial de GitHub CLI para Fedora
            if [ ! -f /etc/yum.repos.d/gh-cli.repo ]; then
                info "Agregando repositorio oficial de GitHub CLI..."
                sudo dnf config-manager --add-repo https://cli.github.com/packages/rpm/gh-cli.repo
            else
                info "Repositorio de GitHub CLI ya configurado"
            fi
            sudo dnf install -y gh
            ;;
        atomic)
            # gh viene en los repositorios de Fedora
            atomic_layer gh || return 1
            info "Tras reiniciar, repite esta opción para autenticarte en GitHub"
            return 0
            ;;
        arch)
            sudo pacman -S --noconfirm github-cli
            ;;
    esac

    info "Configurando GitHub CLI..."
    gh auth login
    gh extension install github/gh-classroom

    success "GitHub CLI instalado y configurado correctamente"
}

# Configurar firma GPG para Git
configure_gpg() {
    info "Configurando firma GPG para Git..."

    # Verificar si ya está configurado GPG para Git
    current_signing_key=$(git config --global user.signingkey 2>/dev/null || echo "")
    gpg_sign_enabled=$(git config --global commit.gpgsign 2>/dev/null || echo "")
    git_email=$(git config --global user.email 2>/dev/null || echo "")

    if [[ -n "$current_signing_key" && "$gpg_sign_enabled" == "true" ]]; then
        success "GPG ya está configurado para Git"
        info "Clave de firma: $current_signing_key"
        info "Firma automática: habilitada"
        return 0
    fi

    # Instalar GPG
    case $DISTRO_FAMILY in
        debian)
            sudo apt install -y gnupg
            ;;
        rpm)
            sudo dnf install -y gnupg2
            ;;
        atomic)
            atomic_layer gnupg2 || return 1
            ;;
        arch)
            sudo pacman -S --noconfirm gnupg
            ;;
    esac
    
    info "Se va a generar una nueva clave GPG. Sigue las instrucciones en pantalla."
    info "Recomendaciones:"
    info "1. Seleccionar RSA and RSA (opción por defecto)"
    info "2. Usar 4096 bits"
    info "3. Elegir tiempo de validez (0 = no expira)"
    info "4. Ingresar nombre real, email (debe coincidir con el de GitHub) y contraseña segura"
    
    if confirm; then
        gpg --full-generate-key
        
        # Obtener el ID de la clave
        key_id=$(select_gpg_key_for_email "$git_email")
        
        if [[ -n "$key_id" ]]; then
            # Exportar clave para GitHub
            gpg --armor --export "$key_id"
            
            info "Copia la clave pública mostrada arriba (incluyendo las líneas BEGIN y END)"
            info "Ve a GitHub → Settings → SSH and GPG keys → Haz clic en 'New GPG key' → Pega la clave"
            
            read -p "Presiona Enter cuando hayas añadido la clave a GitHub..."
            
            # Configurar Git para usar la clave
            git config --global user.signingkey "$key_id"
            git config --global commit.gpgsign true
            
            # Configurar GPG_TTY
            shell_rc=""
            if [[ "$SHELL" == *"bash"* ]]; then
                shell_rc="$HOME/.bashrc"
            elif [[ "$SHELL" == *"zsh"* ]]; then
                shell_rc="$HOME/.zshrc"
            fi
            
            if [[ -n "$shell_rc" ]]; then
                if ! grep -q "export GPG_TTY" "$shell_rc"; then
                    echo "" >> "$shell_rc"
                    echo "export GPG_TTY=\$(tty)" >> "$shell_rc"
                    info "Se ha añadido 'export GPG_TTY=\$(tty)' a $shell_rc"
                fi
            fi
            
            # Configurar cache de contraseña GPG
            set_gpg_agent_option "default-cache-ttl" "34560000"
            set_gpg_agent_option "max-cache-ttl" "34560000"
            info "Se ha configurado el cache de contraseña GPG"

            # Configurar pinentry para evitar problemas con aplicaciones gráficas
            configure_pinentry

            # Solución para macOS si es necesario
            if [[ "$(uname)" == "Darwin" ]]; then
                echo "export GPG_TTY=\$(tty)" >> ~/.gnupg/gpg-agent.conf
                info "Se ha añadido solución para macOS"
            fi
            
            success "GPG configurado correctamente con la clave $key_id"
        else
            error "No se pudo obtener el ID de la clave GPG"
        fi
    else
        info "Configuración de GPG cancelada"
    fi
}

# Limpia entradas duplicadas en gpg-agent.conf manteniendo la última
cleanup_gpg_agent_conf() {
    local file="$HOME/.gnupg/gpg-agent.conf"

    if [ ! -f "$file" ]; then
        info "No existe $file; nada que limpiar"
        return 0
    fi

    local cleaned=false

    for key in "pinentry-program" "default-cache-ttl" "max-cache-ttl"; do
        if grep -q "^${key}[[:space:]]" "$file"; then
            last_line=$(grep "^${key}[[:space:]]" "$file" | tail -n 1)
            sed -i "/^${key}[[:space:]]/d" "$file"
            echo "$last_line" >> "$file"
            cleaned=true
        fi
    done

    if [[ "$cleaned" == true ]]; then
        success "Limpieza de $file completada (se conservaron los últimos valores)"
    else
        info "No se encontraron entradas duplicadas en $file"
    fi
}

# Función para limpiar sistema después de instalaciones - NUEVO
cleanup_system() {
    info "Limpiando sistema..."

    case $DISTRO_FAMILY in
        debian)
            sudo apt autoremove -y
            sudo apt autoclean
            ;;
        rpm)
            sudo dnf autoremove -y
            sudo dnf clean all
            ;;
        atomic)
            # Solo cachés: no se tocan el despliegue pendiente ni el de respaldo
            sudo rpm-ostree cleanup --repomd
            sudo flatpak uninstall --unused -y
            ;;
        arch)
            sudo pacman -Sc --noconfirm
            ;;
    esac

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

# Configurar carpeta de repositorios y directorio por defecto - NUEVO
setup_repos_directory() {
    info "Configurando carpeta de repositorios..."

    # Crear carpeta ~/misRepos si no existe
    if [ ! -d "$HOME/misRepos" ]; then
        mkdir -p "$HOME/misRepos"
        success "Carpeta ~/misRepos creada"
    else
        info "Carpeta ~/misRepos ya existe"
    fi

    # Determinar qué shell está usando el usuario
    SHELL_RC=$(get_shell_rc_file)

    if [[ -n "$SHELL_RC" ]]; then
        # Verificar si ya existe la configuración
        if ! grep -q "cd.*misRepos" "$SHELL_RC"; then
            # Añadir configuración para cambiar al directorio al abrir terminal
            echo "" >> "$SHELL_RC"
            echo "# Cambiar al directorio de repositorios al abrir terminal" >> "$SHELL_RC"
            echo "if [ \"\$PWD\" = \"\$HOME\" ]; then" >> "$SHELL_RC"
            echo "    cd ~/misRepos 2>/dev/null || true" >> "$SHELL_RC"
            echo "fi" >> "$SHELL_RC"

            success "Configuración añadida a $SHELL_RC"
            info "El terminal abrirá en ~/misRepos por defecto"
            info "Para aplicar los cambios: source $SHELL_RC"
        else
            info "La configuración de directorio por defecto ya existe en $SHELL_RC"
        fi
    else
        warning "No se pudo determinar el shell que estás usando. Configuración manual necesaria."
        info "Añade manualmente a tu archivo de configuración de shell:"
        info "if [ \"\$PWD\" = \"\$HOME\" ]; then"
        info "    cd ~/misRepos 2>/dev/null || true"
        info "fi"
    fi

    success "Carpeta de repositorios configurada correctamente"
}

# Descargar repositorios predefinidos
download_repos() {
    info "Descargando repositorios en ~/misRepos..."

    # Asegurar carpeta base
    setup_repos_directory

    # Verificar git
    if ! command -v git &> /dev/null; then
        warning "Git no está instalado. Instalándolo para poder clonar repos..."
        case $DISTRO_FAMILY in
            debian) sudo apt install -y git ;;
            rpm) sudo dnf install -y git ;;
            atomic) atomic_layer git-core; warning "Reinicia y repite esta opción"; return 1 ;;
            arch) sudo pacman -S --noconfirm git ;;
        esac
    fi

    # Lista de repos a clonar
    repos=(
        "https://github.com/mmasias/prg1"
        "https://github.com/mmasias/prg2"
        "https://github.com/mmasias/eda1"
        "https://github.com/mmasias/eda2"
        "https://github.com/mmasias/idsw1"
        "https://github.com/mmasias/idsw2"
    )

    for repo_url in "${repos[@]}"; do
        repo_name=$(basename "$repo_url")
        target_dir="$HOME/misRepos/$repo_name"

        if [ -d "$target_dir/.git" ]; then
            info "Repositorio $repo_name ya existe. Actualizando..."
            if git -C "$target_dir" pull --ff-only; then
                success "$repo_name actualizado"
            else
                warning "No se pudo actualizar $repo_name (revisa el repo manualmente)"
            fi
        else
            info "Clonando $repo_name..."
            if git clone "$repo_url" "$target_dir"; then
                success "$repo_name clonado en ~/misRepos"
            else
                error "Falló la clonación de $repo_name"
            fi
        fi
    done

    success "Repositorios descargados/actualizados"
}

# Función para quitar bloatware - NUEVO
remove_bloatware() {
    info "Quitando bloatware (LibreOffice, Firefox, Thunderbird)..."
    
    warning "Esta opción eliminará LibreOffice, Firefox y Thunderbird del sistema."
    warning "Si usas alguno de estos programas, cancela ahora."
    
    if ! confirm; then
        info "Operación cancelada"
        return 0
    fi
    
    case $DISTRO_FAMILY in
        debian)
            info "Removiendo Firefox..."
            sudo apt purge -y firefox firefox-esr || true
            # Remover paquetes de idiomas de Firefox
            sudo apt purge -y firefox-locale-* firefox-l10n-* || true

            info "Removiendo LibreOffice..."
            sudo apt purge -y libreoffice* || true
            # Remover paquetes de idiomas de LibreOffice
            sudo apt purge -y libreoffice-l10n-* libreoffice-help-* || true

            info "Removiendo Thunderbird..."
            sudo apt purge -y thunderbird || true
            # Remover paquetes de idiomas de Thunderbird
            sudo apt purge -y thunderbird-locale-* || true

            # Prevenir reinstalación automática
            info "Marcando paquetes como retenidos para prevenir reinstalación automática..."
            echo -e "firefox hold\nfirefox-esr hold\nlibreoffice* hold\nthunderbird hold" | sudo dpkg --set-selections 2>/dev/null || true

            # Limpiar paquetes huérfanos con purge
            info "Limpiando dependencias huérfanas..."
            sudo apt autoremove --purge -y

            # Limpiar registros dpkg residuales
            info "Limpiando registros dpkg residuales..."
            dpkg -l | grep "^rc" | awk '{print $2}' | sudo xargs dpkg --purge 2>/dev/null || true
            ;;
        rpm)
            info "Removiendo Firefox..."
            sudo dnf remove -y firefox || true
            # Remover paquetes de idiomas de Firefox
            sudo dnf remove -y firefox-langpacks-* || true

            info "Removiendo LibreOffice..."
            sudo dnf remove -y libreoffice* || true
            # Remover paquetes de idiomas de LibreOffice
            sudo dnf remove -y libreoffice-langpack-* || true

            info "Removiendo Thunderbird..."
            sudo dnf remove -y thunderbird || true
            # Remover paquetes de idiomas de Thunderbird
            sudo dnf remove -y thunderbird-langpacks-* || true

            # Prevenir reinstalación automática (añadir a excludes)
            info "Agregando paquetes a excludes para prevenir reinstalación automática..."
            if ! grep -q "exclude=firefox" /etc/dnf/dnf.conf; then
                echo "exclude=firefox firefox-esr libreoffice* thunderbird" | sudo tee -a /etc/dnf/dnf.conf >/dev/null
            fi

            # Limpiar paquetes huérfanos
            info "Limpiando dependencias huérfanas..."
            sudo dnf autoremove -y

            # Limpiar cache y metadatos
            info "Limpiando cache de dnf..."
            sudo dnf clean all
            ;;
        atomic)
            # Sin Chrome, quitar Firefox dejaría el sistema sin navegador
            if ! command -v google-chrome &> /dev/null && ! atomic_is_queued google-chrome-stable; then
                warning "Chrome no está instalado ni preparado: se conserva Firefox"
                return 0
            fi

            local pkg
            local to_remove=()
            for pkg in firefox firefox-langpacks; do
                if rpm -q "$pkg" &> /dev/null && ! rpm-ostree status --json |
                    jq -e --arg p "$pkg" '.deployments[0]["requested-base-removals"] // [] | index($p) != null' > /dev/null; then
                    to_remove+=("$pkg")
                fi
            done

            if [[ ${#to_remove[@]} -gt 0 ]]; then
                info "Quitando de la imagen base: ${to_remove[*]}"
                if ! sudo rpm-ostree override remove "${to_remove[@]}"; then
                    error "No se pudo quitar Firefox"
                    return 1
                fi
                info "Para recuperarlo: rpm-ostree override reset ${to_remove[*]}"
            else
                info "Firefox ya no está o se quitará al reiniciar"
            fi
            ;;
        arch)
            info "Removiendo Firefox..."
            sudo pacman -Rns --noconfirm firefox || true
            # Remover paquetes de idiomas de Firefox
            sudo pacman -Rns --noconfirm $(pacman -Qq | grep firefox-i18n) 2>/dev/null || true

            info "Removiendo LibreOffice..."
            # En Arch, LibreOffice puede estar instalado como paquetes individuales
            sudo pacman -Rns --noconfirm libreoffice-fresh libreoffice-still || true
            # También remover componentes individuales si existen
            sudo pacman -Rns --noconfirm $(pacman -Qq | grep libreoffice) 2>/dev/null || true

            info "Removiendo Thunderbird..."
            sudo pacman -Rns --noconfirm thunderbird || true
            # Remover paquetes de idiomas de Thunderbird
            sudo pacman -Rns --noconfirm $(pacman -Qq | grep thunderbird-i18n) 2>/dev/null || true

            # Prevenir reinstalación automática agregando a IgnorePkg
            info "Agregando paquetes a IgnorePkg para prevenir reinstalación automática..."
            if ! grep -q "IgnorePkg.*firefox" /etc/pacman.conf; then
                sudo sed -i '/^#IgnorePkg/a IgnorePkg = firefox libreoffice-fresh libreoffice-still thunderbird' /etc/pacman.conf
            fi

            # Limpiar cache de pacman
            info "Limpiando cache de pacman..."
            sudo pacman -Sc --noconfirm

            # Verificar paquetes huérfanos adicionales
            info "Verificando paquetes huérfanos adicionales..."
            orphans=$(pacman -Qdtq 2>/dev/null) || true
            if [[ -n "$orphans" ]]; then
                sudo pacman -Rns --noconfirm $orphans || true
            fi
            ;;
    esac
    
    # Limpiar configuraciones de usuario (opcional)
    info "¿Deseas también eliminar las configuraciones de usuario de estos programas?"
    warning "Esto borrará perfiles, marcadores, emails guardados, etc."
    
    if confirm; then
        info "Eliminando configuraciones de usuario..."
        
        # Firefox
        rm -rf ~/.mozilla/firefox/ 2>/dev/null || true
        rm -rf ~/.cache/mozilla/ 2>/dev/null || true
        
        # LibreOffice
        rm -rf ~/.config/libreoffice/ 2>/dev/null || true
        rm -rf ~/.libreoffice/ 2>/dev/null || true
        
        # Thunderbird
        rm -rf ~/.thunderbird/ 2>/dev/null || true
        rm -rf ~/.cache/thunderbird/ 2>/dev/null || true
        
        success "Configuraciones de usuario eliminadas"
    else
        info "Configuraciones de usuario conservadas"
    fi
    
    success "Bloatware removido correctamente"
    info "Nota: Si instalaste Google Chrome, ahora será tu navegador principal"
}

# Función para verificar estado de instalaciones
check_status() {
    clear
    echo "======================================"
    echo "  ESTADO DE INSTALACIÓN"
    echo "======================================"
    echo "Distribución: $DISTRO ($DISTRO_FAMILY)"
    echo
    
    # Función auxiliar para verificar estado
    check_item() {
        local name="$1"
        local command="$2"
        # $3 (opcional): paquete rpm-ostree o ID de Flatpak equivalente en Fedora Atomic
        
        printf "%-40s " "$name:"
        if command -v "$command" &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO${NC}"
            return 0
        elif [[ "$DISTRO_FAMILY" == "atomic" && "$3" == *.*.* ]] && flatpak info "$3" &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO (Flatpak)${NC}"
            return 0
        elif [[ "$DISTRO_FAMILY" == "atomic" && -n "$3" ]] && atomic_is_queued "$3"; then
            echo -e "${YELLOW}↻ PENDIENTE DE REINICIO${NC}"
            return 1
        else
            echo -e "${RED}✗ NO INSTALADO${NC}"
            return 1
        fi
    }
    
    # Función auxiliar para verificar configuración
    check_config() {
        local name="$1"
        local check_command="$2"
        
        printf "%-40s " "$name:"
        if eval "$check_command" &> /dev/null; then
            echo -e "${GREEN}✓ CONFIGURADO${NC}"
            return 0
        else
            echo -e "${RED}✗ NO CONFIGURADO${NC}"
            return 1
        fi
    }
    
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "HERRAMIENTAS BÁSICAS"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "curl" "curl"
    check_item "wget" "wget"
    check_item "git" "git"
    check_item "unzip" "unzip"
    
    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "CONFIGURACIÓN DE GIT"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_config "Git user.name" "git config --global user.name"
    check_config "Git user.email" "git config --global user.email"
    check_config "Git GPG signing" "git config --global commit.gpgsign | grep -q 'true'"
    
    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "NAVEGADORES"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "Google Chrome" "google-chrome" "google-chrome-stable"
    
    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "DESARROLLO"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "Java (JDK)" "java" "java-latest-openjdk-devel"
    check_item "graphviz" "dot" "graphviz"
    check_item "PlantUML" "plantuml" "plantuml"
    check_item "Visual Studio Code" "code" "code"
    check_item "GitHub CLI" "gh" "gh"
    
    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "MULTIMEDIA"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "Spotify" "spotify" "com.spotify.Client"
    check_item "VLC" "vlc" "org.videolan.VLC"
    check_item "KDEnLive" "kdenlive" "org.kde.kdenlive"
    
    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "UTILIDADES"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "Node.js" "node"
    check_item "npm" "npm"
    check_item "nvm" "nvm"
    check_item "tree" "tree"
    check_item "htop" "htop" "htop"
    check_item "fastfetch" "fastfetch" "fastfetch"
    check_item "bat" "bat" "bat"
    check_item "ripgrep" "rg" "ripgrep"
    check_item "tmux" "tmux" "tmux"
    check_item "vim" "vim" "vim-enhanced"
    check_item "eza" "eza" "eza"
    check_item "bundungun" "bundungun"
    check_item "corral" "corral"
    check_item "Terminator" "terminator" "terminator"
    check_item "Tailscale" "tailscale" "tailscale"
    if [[ "$DISTRO_FAMILY" != "atomic" ]]; then
        check_item "VirtualBox" "virtualbox"
    fi
    check_item "DOSBox-X" "dosbox-x" "com.dosbox_x.DOSBox-X"
    
    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "PERSONALIZACIÓN"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    check_item "oh-my-posh" "oh-my-posh"
    
    # Verificar configuración de oh-my-posh
    if [[ "$SHELL" == *"bash"* ]]; then
        check_config "oh-my-posh en .bashrc" "grep -q 'oh-my-posh init' ~/.bashrc"
    elif [[ "$SHELL" == *"zsh"* ]]; then
        check_config "oh-my-posh en .zshrc" "grep -q 'oh-my-posh init' ~/.zshrc"
    fi
    
    # Verificar carpeta de repos
    printf "%-40s " "Carpeta ~/misRepos:"
    if [ -d "$HOME/misRepos" ]; then
        echo -e "${GREEN}✓ CREADA${NC}"
    else
        echo -e "${RED}✗ NO CREADA${NC}"
    fi
    
    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "AGENTES DE IA"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    
    # Verificar agentes de IA (requieren npm)
    if command -v npm &> /dev/null; then
        printf "%-40s " "Claude Code:"
        if npm list -g @anthropic-ai/claude-code &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO${NC}"
        else
            echo -e "${RED}✗ NO INSTALADO${NC}"
        fi
        
        printf "%-40s " "Gemini CLI:"
        if npm list -g @google/gemini-cli &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO${NC}"
        else
            echo -e "${RED}✗ NO INSTALADO${NC}"
        fi
        
        printf "%-40s " "Codex:"
        if npm list -g @openai/codex &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO${NC}"
        else
            echo -e "${RED}✗ NO INSTALADO${NC}"
        fi

        printf "%-40s " "Qwen Code:"
        if npm list -g @qwen-code/qwen-code &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO${NC}"
        else
            echo -e "${RED}✗ NO INSTALADO${NC}"
        fi

        printf "%-40s " "OpenCode AI:"
        if npm list -g opencode-ai &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO${NC}"
        else
            echo -e "${RED}✗ NO INSTALADO${NC}"
        fi

        printf "%-40s " "Coding Helper (Z.ai):"
        if npm list -g @z_ai/coding-helper &> /dev/null; then
            echo -e "${GREEN}✓ INSTALADO${NC}"
        else
            echo -e "${RED}✗ NO INSTALADO${NC}"
        fi
    else
        echo -e "${YELLOW}[INFO]${NC} npm no está instalado. Los agentes de IA requieren Node.js/npm."
    fi

    echo
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "OLLAMA HEADLESS"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    if systemctl list-unit-files ollama.service &> /dev/null; then
        local ollama_wanted_by
        ollama_wanted_by=$(systemctl show ollama.service -p WantedBy --value 2>/dev/null)
        printf "%-40s " "ollama.service target:"
        if [[ "$ollama_wanted_by" == "multi-user.target" ]]; then
            echo -e "${GREEN}✓ multi-user.target${NC}"
        else
            echo -e "${RED}✗ $ollama_wanted_by (debería ser multi-user.target)${NC}"
        fi
    else
        printf "%-40s " "ollama.service target:"
        echo -e "${YELLOW}- Ollama no instalado${NC}"
    fi
    check_item "modo-texto" "modo-texto"
    check_item "modo-grafico" "modo-grafico"

    echo
    echo "======================================"
}

# Instalación completa en Fedora Atomic, en dos fases separadas por un reinicio
install_all_atomic() {
    local pkg
    local missing=()
    for pkg in "${ATOMIC_PKGS_ALL[@]}"; do
        rpm -q --whatprovides "$pkg" &> /dev/null || missing+=("$pkg")
    done

    if [[ ${#missing[@]} -eq 0 ]]; then
        info "FASE 2 de 2: cuentas y firma"
        if ! git config --global user.email &> /dev/null; then
            configure_git
        fi
        install_browsers
        install_github_cli
        configure_gpg
        cleanup_system
        success "Fase 2 terminada"
        return 0
    fi

    info "FASE 1 de 2: instalación. Después habrá que reiniciar y repetir esta opción."

    # Primero lo que hace preguntas o va en la carpeta personal; los paquetes RPM se
    # acumulan y se instalan juntos al final
    ATOMIC_DEFER=true
    install_dependencies  # Incluye Node.js
    configure_git
    install_agents  # Incluye layout de Terminator + bundungun
    install_oh_my_posh
    configure_kde_desktops
    configure_konsole
    configure_spectacle
    configure_ollama_systemd_target  # no-op si Ollama no está instalado
    configure_modo_texto_launcher
    setup_repos_directory
    download_repos
    install_spotify
    install_vlc
    install_utilities
    install_tailscale
    ATOMIC_DEFER=false

    if ! atomic_layer "${ATOMIC_PKGS_ALL[@]}"; then
        error "Fase 1 incompleta. Revisa el error y repite esta opción."
        return 1
    fi

    remove_bloatware

    success "Fase 1 terminada. Tras reiniciar, repite esta opción para la fase 2 (GitHub y GPG)."
    atomic_reboot_notice
}

# Menú principal - REORGANIZADO
show_menu() {
    clear
    local pretty_name="${PRETTY_NAME:-$DISTRO}"
    pretty_name="${pretty_name//\"/}"
    local git_user
    git_user=$(git config --global user.name 2>/dev/null || true)

    # Estado rápido de apps
    local chrome_status="Chrome:-"
    local code_status="VSCode:-"
    if command -v google-chrome &> /dev/null; then chrome_status="Chrome"; fi
    if command -v code &> /dev/null; then code_status="VSCode"; fi

    # Estado de agentes - [Consejo de sabios]/Standalone
    local agent_c=$(command -v claude &> /dev/null && echo "C" || echo "-")
    local agent_o=$(command -v opencode &> /dev/null && echo "O" || echo "-")
    local agent_g=$(command -v gemini &> /dev/null && echo "G" || echo "-")
    local agent_q=$(command -v qwen &> /dev/null && echo "Q" || echo "-")
    local agent_x=$(command -v codex &> /dev/null && echo "C" || echo "-")
    local agent_h=$(npm list -g @z_ai/coding-helper &> /dev/null 2>&1 && echo "H" || echo "-")
    local agents_summary="[$agent_c/$agent_o/$agent_g/$agent_q]/$agent_x/$agent_h"

    # Construir línea de herramientas
    local tools_line=""
    if [[ -n "$git_user" ]]; then
        tools_line="git: $git_user | "
    fi
    tools_line="$tools_line$chrome_status | $code_status | Agentes: $agents_summary"

    echo "SCRIPT DE CONFIGURACIÓN LINUX"
    echo "$USER@$pretty_name"
    echo "$tools_line"
    echo "=============================================="
    echo
    printf "%-45s %s\n" "1)  Todo!" "2)  Dependencias básicas"
    printf "%-45s %s\n" "3)  Configurar Git" "4)  Google Chrome"
    printf "%-45s %s\n" "5)  JDK & graphviz" "6)  PlantUML"
    printf "%-45s %s\n" "7)  Visual Studio Code" "8)  Workspace IA (Agentes + bundungun)"
    printf "%-45s %s\n" "9)  GitHub CLI" "10) Configurar firma GPG"
    printf "%-45s %s\n" "11) Spotify" "12) VLC"
    printf "%-45s %s\n" "13) Utilitarios" "14) oh-my-posh"
    printf "%-45s %s\n" "15) Carpeta repo" "16) Descargar repos"
    printf "%-45s %s\n" "17) Limpiar sistema" "18) Quitar bloatware"
    printf "%-45s %s\n" "19) SysInfo" "20) Ver estado"
    printf "%-45s %s\n" "21) Ollama headless (target + modo-texto)" "22) Escritorios, Konsole y capturas (KDE)"
    printf "%-45s %s\n" "23) Tailscale" "24) Comprobar Java, Secure Boot y kernels"
    printf "%-45s %s\n" "25) Quitar efectos y animaciones (KDE)" ""
    printf "%-45s %s\n" "99)  Salir" ""
    echo
    read -p "Ingresa tu opción: " option
    
    case $option in
        1)
            if [[ "$DISTRO_FAMILY" == "atomic" ]]; then
                install_all_atomic
            else
                # Instalación completa
                install_dependencies  # Incluye Node.js
                configure_git
                install_browsers
                install_jdk_and_graphviz
                install_plantuml
                install_vscode
                install_agents  # Incluye Terminator + bundungun
                install_github_cli
                configure_gpg
                install_spotify
                install_vlc
                install_utilities
                install_oh_my_posh
                configure_kde_desktops
                configure_konsole
                configure_spectacle
                install_tailscale
                configure_ollama_systemd_target  # no-op si Ollama no está instalado
                configure_modo_texto_launcher
                setup_repos_directory
                download_repos
                remove_bloatware
                cleanup_system
                finish_installation
            fi
            ;;
        2) install_dependencies ;;
        3) configure_git ;;
        4) install_browsers ;;
        5) install_jdk_and_graphviz ;;
        6) install_plantuml ;;
        7) install_vscode ;;
        8) install_agents ;;
        9) install_github_cli ;;
        10) configure_gpg ;;
        11) install_spotify ;;
        12) install_vlc ;;
        13) install_utilities ;;
        14) install_oh_my_posh ;;
        15) setup_repos_directory ;;
        16) download_repos ;;
        17) cleanup_system ;;
        18) remove_bloatware ;;
        19)
            echo "Información del sistema:"
            echo "OS: $PRETTY_NAME"
            echo "Kernel: $(uname -r)"
            echo "Arquitectura: $(uname -m)"
            echo "Uptime: $(uptime -p)"
            echo "Memoria: $(free -h | grep Mem | awk '{print $3"/"$2}')"
            if command -v lscpu &> /dev/null; then
                echo "CPU: $(lscpu | grep 'Model name' | cut -d':' -f2 | sed 's/^ *//')"
            fi
            ;;
        20) check_status ;;
        21) configure_ollama_systemd_target; configure_modo_texto_launcher ;;
        22) configure_kde_desktops; configure_konsole; configure_spectacle ;;
        23) install_tailscale ;;
        24) finish_installation ;;
        25) disable_kde_effects ;;
        99)
            echo "¡Gracias por usar el script!"
            exit 0
            ;;
        *)
            error "Opción inválida"
            ;;
    esac
    
    if [[ "$DISTRO_FAMILY" == "atomic" && "$option" != 1 ]]; then
        atomic_reboot_notice
    fi

    read -p "Presiona Enter para continuar..."
    show_menu
}

# Punto de entrada principal
main() {
    # Verificar si el script se ejecuta como root
    if [[ $EUID -eq 0 ]]; then
        error "Este script no debe ejecutarse como root directamente."
        info "Usa 'bash $0' como usuario normal."
        exit 1
    fi

    # Detectar distribución
    detect_distro

    # Detectar si se ejecuta desde pipe (curl | bash)
    if [ ! -t 0 ]; then
        info "Ejecutando instalación completa automática..."
        if [[ "$DISTRO_FAMILY" == "atomic" ]]; then
            install_all_atomic
            exit $?
        fi
        install_dependencies  # Incluye Node.js
        configure_git
        install_browsers
        install_jdk_and_graphviz
        install_plantuml
        install_vscode
        install_agents  # Incluye Terminator + bundungun
        install_github_cli
        configure_gpg
        install_spotify
        install_vlc
        install_utilities
        install_oh_my_posh
        configure_kde_desktops
        configure_konsole
        configure_spectacle
        install_tailscale
        configure_ollama_systemd_target  # no-op si Ollama no está instalado
        configure_modo_texto_launcher
        setup_repos_directory
        download_repos
        remove_bloatware
        cleanup_system
        finish_installation
        success "¡Instalación completa terminada!"
        exit 0
    fi

    # Mostrar menú solo si se ejecuta interactivamente
    show_menu
}

# Función para detectar entorno de escritorio
detect_desktop_environment() {
    if [[ "$XDG_CURRENT_DESKTOP" == *"KDE"* ]] || [[ "$DESKTOP_SESSION" == *"kde"* ]]; then
        echo "kde"
    elif [[ "$XDG_CURRENT_DESKTOP" == *"GNOME"* ]] || [[ "$DESKTOP_SESSION" == *"gnome"* ]]; then
        echo "gnome"
    elif [[ "$XDG_CURRENT_DESKTOP" == *"Pantheon"* ]] || [[ "$DESKTOP_SESSION" == *"pantheon"* ]]; then
        # Elementary OS usa Pantheon (basado en GNOME)
        echo "gnome"
    elif [[ "$XDG_CURRENT_DESKTOP" == *"XFCE"* ]]; then
        echo "xfce"
    else
        echo "generic"
    fi
}

# Función para configurar pinentry según el escritorio
configure_pinentry() {
    local desktop_env=$(detect_desktop_environment)
    info "Configurando pinentry para entorno $desktop_env..."
    
    case $DISTRO_FAMILY in
        debian)
            case $desktop_env in
                kde)
                    sudo apt install -y pinentry-qt
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-qt"
                    ;;
                gnome)
                    sudo apt install -y pinentry-gnome3
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-gnome3"
                    ;;
                *)
                    sudo apt install -y pinentry-gtk2
                    # Detectar nombre real del ejecutable (puede ser pinentry-gtk2 o pinentry-gtk-2)
                    if [ -x /usr/bin/pinentry-gtk-2 ]; then
                        set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-gtk-2"
                    elif [ -x /usr/bin/pinentry-gtk2 ]; then
                        set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-gtk2"
                    else
                        warning "No se encontró el ejecutable de pinentry-gtk2"
                    fi
                    ;;
            esac
            ;;
        rpm)
            case $desktop_env in
                kde)
                    sudo dnf install -y pinentry-qt
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-qt"
                    ;;
                gnome)
                    sudo dnf install -y pinentry-gnome3
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-gnome3"
                    ;;
                *)
                    sudo dnf install -y pinentry-gtk
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-gtk"
                    ;;
            esac
            ;;
        atomic)
            # La imagen base ya trae pinentry; se elige el gráfico adecuado
            local pinentry
            local candidates=(/usr/bin/pinentry-gnome3 /usr/bin/pinentry-qt /usr/bin/pinentry)
            if [[ "$desktop_env" == "kde" ]]; then
                candidates=(/usr/bin/pinentry-qt /usr/bin/pinentry)
            fi
            for pinentry in "${candidates[@]}"; do
                if [ -x "$pinentry" ]; then
                    set_gpg_agent_option "pinentry-program" "$pinentry"
                    break
                fi
            done
            ;;
        arch)
            case $desktop_env in
                kde)
                    sudo pacman -S --noconfirm pinentry-qt
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-qt"
                    ;;
                gnome)
                    sudo pacman -S --noconfirm pinentry-gnome
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-gnome3"
                    ;;
                *)
                    sudo pacman -S --noconfirm pinentry-gtk
                    set_gpg_agent_option "pinentry-program" "/usr/bin/pinentry-gtk2"
                    ;;
            esac
            ;;
    esac
    
    # Reiniciar agente GPG
    gpgconf --kill gpg-agent
    gpgconf --launch gpg-agent
    
    success "Pinentry configurado correctamente para $desktop_env"
}

# Ejecutar script
main
