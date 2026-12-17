#!/usr/bin/env bash
#
# Instalador de dotfiles de BetThical
# Arch Linux + niri/Wayland + zsh
#
# Uso rápido:
#   ./install.sh --dry-run     # ver qué haría
#   ./install.sh               # instalar todo
#   ./install.sh --links-only  # solo enlaces, sin paquetes
#   ./install.sh --uninstall   # quitar enlaces (los backups se conservan)
#
set -Eeuo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
HOME_DIR="${HOME:?HOME no está definido}"
BACKUP_ROOT="$HOME_DIR/.dotfiles-backup"
BACKUP_DIR=""

DRY_RUN=0
ASSUME_YES=0
INSTALL_PACKAGES=1
INSTALL_AUR=1
INSTALL_EXTRAS=0
INSTALL_OMZ=1
LINK_FILES=1
MODE="install"

if [[ -t 1 ]]; then
    C_RESET=$'\033[0m'
    C_BOLD=$'\033[1m'
    C_GREEN=$'\033[32m'
    C_YELLOW=$'\033[33m'
    C_RED=$'\033[31m'
    C_BLUE=$'\033[34m'
else
    C_RESET="" C_BOLD="" C_GREEN="" C_YELLOW="" C_RED="" C_BLUE=""
fi

log()  { printf '%s==>%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
ok()   { printf '%s  ✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%s  !%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
die()  { printf '%s  ✗%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Instalador de dotfiles (Arch Linux + niri)

Opciones:
  --dry-run         Muestra lo que haría, sin tocar nada.
  -y, --yes         No pide confirmación (útil para automatizar).
  --links-only      Solo crea enlaces simbólicos (no paquetes ni oh-my-zsh).
  --packages-only   Solo instala paquetes (no enlaces).
  --no-packages     No instala paquetes.
  --no-aur          No instala paquetes de AUR.
  --extras          Instala también packages/extras.txt (juegos, VirtualBox,
                    impresora, rofi/hypr, servicios...).
  --no-oh-my-zsh    No instala oh-my-zsh.
  --uninstall       Elimina los enlaces simbólicos que apuntan a este repo.
  -h, --help        Muestra esta ayuda.

Variables útiles:
  GIT_NAME="Tu Nombre" GIT_EMAIL="tu@email" ./install.sh
  Crea ~/.gitconfig.local si no existe.

Los paquetes de sistema (kernel, NVIDIA, GRUB...) están en
packages/system.txt y NO se instalan automáticamente.
EOF
}

parse_args() {
    while (($#)); do
        case "$1" in
            --dry-run)        DRY_RUN=1 ;;
            -y|--yes)         ASSUME_YES=1 ;;
            --links-only)     INSTALL_PACKAGES=0; INSTALL_OMZ=0 ;;
            --packages-only)  LINK_FILES=0; INSTALL_OMZ=0 ;;
            --no-packages)    INSTALL_PACKAGES=0 ;;
            --no-aur)         INSTALL_AUR=0 ;;
            --extras)         INSTALL_EXTRAS=1 ;;
            --no-oh-my-zsh)   INSTALL_OMZ=0 ;;
            --uninstall)      MODE="uninstall" ;;
            -h|--help)        usage; exit 0 ;;
            *)                die "Opción desconocida: $1 (usa --help)" ;;
        esac
        shift
    done
}

confirm() {
    local prompt="$1" reply=""
    if ((ASSUME_YES)); then
        return 0
    fi
    [[ -t 0 ]] || return 0
    read -r -p "$prompt [s/N] " reply || return 1
    [[ "$reply" =~ ^[sSyY]$ ]]
}

as_root() {
    if ((EUID == 0)); then
        "$@"
    else
        sudo "$@"
    fi
}

require_arch() {
    [[ -f /etc/arch-release ]] || die "Este script está pensado para Arch Linux."
}

read_pkg_list() {
    local file="$1"
    [[ -f "$file" ]] || return 0
    sed -e 's/#.*//' -e 's/[[:space:]]//g' "$file" | grep -v '^$' || true
}

# ---------------------------------------------------------------------------
# Paquetes
# ---------------------------------------------------------------------------

install_official_array() {
    local label="$1"; shift
    local -a wanted=("$@") available=() missing=()
    local p

    ((${#wanted[@]})) || return 0

    for p in "${wanted[@]}"; do
        if pacman -Qq "$p" >/dev/null 2>&1; then
            continue
        fi
        if pacman -Si "$p" >/dev/null 2>&1; then
            available+=("$p")
        else
            missing+=("$p")
        fi
    done

    if ((${#missing[@]})); then
        warn "No están en los repos oficiales (se omiten): ${missing[*]}"
    fi
    ((${#available[@]})) || return 0

    log "Instalando ${#available[@]} paquetes oficiales ($label)..."
    if ((DRY_RUN)); then
        printf '    sudo pacman -S --needed --noconfirm %s\n' "${available[*]}"
        return 0
    fi
    as_root pacman -S --needed --noconfirm "${available[@]}"
}

ensure_aur_helper() {
    AUR_HELPER="$(command -v yay || command -v paru || true)"
    if [[ -n "$AUR_HELPER" ]]; then
        return 0
    fi

    if ((DRY_RUN)); then
        log "Instalaría yay-bin desde AUR para gestionar el resto de paquetes AUR."
        AUR_HELPER="yay"
        return 0
    fi

    command -v git >/dev/null 2>&1 || { warn "Falta git para compilar yay-bin."; return 1; }
    command -v makepkg >/dev/null 2>&1 || { warn "Falta base-devel para compilar yay-bin."; return 1; }

    log "No hay yay/paru. Compilando yay-bin desde AUR..."
    local tmp
    tmp="$(mktemp -d)"
    if ! git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"; then
        rm -rf "$tmp"
        warn "No se pudo clonar yay-bin."
        return 1
    fi
    if ! (cd "$tmp/yay-bin" && makepkg -si --noconfirm); then
        rm -rf "$tmp"
        warn "No se pudo instalar yay-bin."
        return 1
    fi
    rm -rf "$tmp"
    hash -r
    AUR_HELPER="$(command -v yay || command -v paru || true)"
    [[ -n "$AUR_HELPER" ]]
}

install_aur_array() {
    local label="$1"; shift
    local -a wanted=("$@") missing=()
    local p

    ((${#wanted[@]})) || return 0

    if ((!INSTALL_AUR)); then
        warn "AUR desactivado con --no-aur: se omiten ${wanted[*]}"
        return 0
    fi

    for p in "${wanted[@]}"; do
        pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p")
    done
    ((${#missing[@]})) || return 0

    ensure_aur_helper || { warn "Sin helper de AUR; se omiten: ${missing[*]}"; return 0; }

    log "Instalando ${#missing[@]} paquetes AUR ($label)..."
    if ((DRY_RUN)); then
        printf '    %s -S --needed --noconfirm %s\n' "$AUR_HELPER" "${missing[*]}"
        return 0
    fi
    if ! "$AUR_HELPER" -S --needed --noconfirm "${missing[@]}"; then
        warn "Algún paquete AUR falló. Revisa la salida anterior."
    fi
}

install_packages() {
    log "Paquetes: revisa packages/*.txt antes de continuar."
    if ((DRY_RUN == 0 && EUID != 0)); then
        command -v sudo >/dev/null 2>&1 || die "Necesitas sudo para instalar paquetes."
        sudo -v || die "No se pudo autenticar con sudo."
    fi
    if ((EUID == 0)); then
        warn "Estás ejecutando como root; los paquetes se instalarán como root."
    fi

    local -a official=()
    mapfile -t official < <(read_pkg_list "$REPO_DIR/packages/pacman.txt")
    if ((${#official[@]})); then
        install_official_array "entorno" "${official[@]}"
    fi

    local -a aur=()
    mapfile -t aur < <(read_pkg_list "$REPO_DIR/packages/aur.txt")
    if ((${#aur[@]})); then
        install_aur_array "apps" "${aur[@]}"
    fi

    if ((INSTALL_EXTRAS)); then
        local -a extras=() extra_official=() extra_aur=()
        mapfile -t extras < <(read_pkg_list "$REPO_DIR/packages/extras.txt")
        for p in "${extras[@]}"; do
            if pacman -Qq "$p" >/dev/null 2>&1; then
                continue
            fi
            if pacman -Si "$p" >/dev/null 2>&1; then
                extra_official+=("$p")
            else
                extra_aur+=("$p")
            fi
        done
        install_official_array "extras" "${extra_official[@]}"
        install_aur_array "extras" "${extra_aur[@]}"
    else
        log "Extras omitidos (usa --extras para juegos, VirtualBox, impresora, rofi/hypr...)."
    fi
}

install_oh_my_zsh() {
    if [[ -d "$HOME_DIR/.oh-my-zsh" ]]; then
        ok "oh-my-zsh ya está instalado."
        return 0
    fi
    if ((DRY_RUN)); then
        log "Clonaría oh-my-zsh en ~/.oh-my-zsh."
        return 0
    fi
    command -v git >/dev/null 2>&1 || { warn "Falta git; no se instala oh-my-zsh."; return 0; }
    log "Instalando oh-my-zsh..."
    if RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
        git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME_DIR/.oh-my-zsh"; then
        ok "oh-my-zsh instalado."
    else
        warn "No se pudo instalar oh-my-zsh; .zshrc lo detectará al arrancar."
    fi
}

# ---------------------------------------------------------------------------
# Enlaces y backups
# ---------------------------------------------------------------------------

backup_path() {
    local target="$1" rel
    rel="${target#"$HOME_DIR"/}"

    if ((DRY_RUN)); then
        printf '    backup: %s -> %s\n' "$target" "$BACKUP_ROOT/<timestamp>/$rel"
        return 0
    fi
    if [[ -z "$BACKUP_DIR" ]]; then
        BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)"
    fi
    mkdir -p -- "$(dirname -- "$BACKUP_DIR/$rel")"
    mv -- "$target" "$BACKUP_DIR/$rel"
    ok "Backup: ~/${rel} -> ${BACKUP_DIR#"$HOME_DIR"/}/$rel"
}

link_path() {
    local source="$1" target="$2"

    if [[ -L "$target" ]] && [[ "$(readlink -f -- "$target" 2>/dev/null || true)" == "$(readlink -f -- "$source")" ]]; then
        ok "Ya enlazado: ~/${target#"$HOME_DIR"/}"
        return 0
    fi

    if [[ -e "$target" || -L "$target" ]]; then
        backup_path "$target"
    fi

    if ((DRY_RUN)); then
        printf '    ln -s %q %q\n' "$source" "$target"
        return 0
    fi

    mkdir -p -- "$(dirname -- "$target")"
    ln -s -- "$source" "$target"
    ok "Enlazado: ~/${target#"$HOME_DIR"/}"
}

link_dotfiles() {
    local src base

    log "Enlazando dotfiles en $HOME_DIR..."

    for src in "$REPO_DIR"/home/.* "$REPO_DIR"/home/*; do
        [[ -e "$src" ]] || continue
        base="${src##*/}"
        case "$base" in
            .|..|.config) continue ;;
        esac
        link_path "$src" "$HOME_DIR/$base"
    done

    for src in "$REPO_DIR"/home/.config/*; do
        [[ -e "$src" ]] || continue
        link_path "$src" "$HOME_DIR/.config/${src##*/}"
    done

    link_path "$REPO_DIR/assets/fonts/JetBrainsMonoNerdFont" \
        "$HOME_DIR/.local/share/fonts/JetBrainsMonoNerdFont"
    link_path "$REPO_DIR/assets/fonts/ComicNeue" \
        "$HOME_DIR/.local/share/fonts/ComicNeue"
    # SF Pro Display es una fuente propietaria de Apple: no se incluye en el
    # repo público. Si existe una copia local (ignorada por Git), se enlaza.
    if [[ -d "$REPO_DIR/assets/fonts/SFProDisplay" ]]; then
        link_path "$REPO_DIR/assets/fonts/SFProDisplay" \
            "$HOME_DIR/.local/share/fonts/SFProDisplay"
    else
        warn "SF Pro Display no está incluida (fuente propietaria de Apple); se omite."
    fi
    link_path "$REPO_DIR/assets/themes/Gruvbox-Material-Dark" \
        "$HOME_DIR/.themes/Gruvbox-Material-Dark"
    link_path "$REPO_DIR/assets/themes/Gruvbox-Material-Dark-HIDPI" \
        "$HOME_DIR/.themes/Gruvbox-Material-Dark-HIDPI"
    link_path "$REPO_DIR/assets/icons/Gruvbox-Material-Dark" \
        "$HOME_DIR/.local/share/icons/Gruvbox-Material-Dark"
    link_path "$REPO_DIR/assets/wallpapers/mundo_ardiendo.png" \
        "$HOME_DIR/Pictures/mundo_ardiendo.png"
}

unlink_path() {
    local source="$1" target="$2"

    if [[ -L "$target" ]] && [[ "$(readlink -- "$target")" == "$source" ]]; then
        if ((DRY_RUN)); then
            printf '    rm %q\n' "$target"
        else
            rm -- "$target"
            ok "Desenlazado: ~/${target#"$HOME_DIR"/}"
        fi
    fi
}

unlink_dotfiles() {
    local src base

    for src in "$REPO_DIR"/home/.* "$REPO_DIR"/home/*; do
        [[ -e "$src" ]] || continue
        base="${src##*/}"
        case "$base" in
            .|..|.config) continue ;;
        esac
        unlink_path "$src" "$HOME_DIR/$base"
    done

    for src in "$REPO_DIR"/home/.config/*; do
        [[ -e "$src" ]] || continue
        unlink_path "$src" "$HOME_DIR/.config/${src##*/}"
    done

    unlink_path "$REPO_DIR/assets/fonts/JetBrainsMonoNerdFont" \
        "$HOME_DIR/.local/share/fonts/JetBrainsMonoNerdFont"
    unlink_path "$REPO_DIR/assets/fonts/ComicNeue" \
        "$HOME_DIR/.local/share/fonts/ComicNeue"
    unlink_path "$REPO_DIR/assets/fonts/SFProDisplay" \
        "$HOME_DIR/.local/share/fonts/SFProDisplay"
    unlink_path "$REPO_DIR/assets/themes/Gruvbox-Material-Dark" \
        "$HOME_DIR/.themes/Gruvbox-Material-Dark"
    unlink_path "$REPO_DIR/assets/themes/Gruvbox-Material-Dark-HIDPI" \
        "$HOME_DIR/.themes/Gruvbox-Material-Dark-HIDPI"
    unlink_path "$REPO_DIR/assets/icons/Gruvbox-Material-Dark" \
        "$HOME_DIR/.local/share/icons/Gruvbox-Material-Dark"
    unlink_path "$REPO_DIR/assets/wallpapers/mundo_ardiendo.png" \
        "$HOME_DIR/Pictures/mundo_ardiendo.png"
}

ensure_git_identity() {
    local file="$HOME_DIR/.gitconfig.local"
    if [[ -e "$file" ]]; then
        ok "Identidad Git local ya existe: ~/.gitconfig.local"
        return 0
    fi

    local name="${GIT_NAME:-}" email="${GIT_EMAIL:-}"
    if [[ -z "$name" ]]; then
        name="$(git config --global user.name 2>/dev/null || true)"
    fi
    if [[ -z "$email" ]]; then
        email="$(git config --global user.email 2>/dev/null || true)"
    fi

    if [[ -z "$name" ]] && ((ASSUME_YES == 0 && DRY_RUN == 0)) && [[ -t 0 ]]; then
        read -r -p "Nombre para Git: " name || true
    fi
    if [[ -z "$email" ]] && ((ASSUME_YES == 0 && DRY_RUN == 0)) && [[ -t 0 ]]; then
        read -r -p "Email para Git: " email || true
    fi

    if ((DRY_RUN)); then
        if [[ -n "$name" && -n "$email" ]]; then
            log "Crearía ~/.gitconfig.local con user.name=$name y user.email=$email"
        else
            warn "No hay identidad Git; crearías ~/.gitconfig.local a mano."
        fi
        return 0
    fi

    if [[ -n "$name" && -n "$email" ]]; then
        cat > "$file" <<EOF
[user]
	name = $name
	email = $email
EOF
        ok "Creado ~/.gitconfig.local (identidad Git)."
    else
        cat > "$file" <<'EOF'
# Rellena tu identidad para Git (este archivo NO está en el repo):
# [user]
#     name = Tu Nombre
#     email = tu@email.com
EOF
        warn "Crea tu identidad en ~/.gitconfig.local antes de hacer commits."
    fi
}

refresh_caches() {
    if command -v fc-cache >/dev/null 2>&1; then
        if ((DRY_RUN)); then
            log "Actualizaría la caché de fuentes (fc-cache -f)."
        else
            log "Actualizando caché de fuentes..."
            fc-cache -f >/dev/null
            ok "Caché de fuentes actualizada."
        fi
    fi

    if command -v zsh >/dev/null 2>&1 && [[ -f "$HOME_DIR/.zshrc" ]]; then
        if ((DRY_RUN)); then
            log "Validaría ~/.zshrc con zsh -n."
        elif zsh -n "$HOME_DIR/.zshrc"; then
            ok "~/.zshrc tiene sintaxis válida."
        else
            warn "~/.zshrc tiene errores de sintaxis."
        fi
    fi
}

summary() {
    local latest=""
    if ((DRY_RUN)); then
        printf '\n%sSimulación completada%s\n' "$C_BOLD" "$C_RESET"
    else
        printf '\n%sDotfiles instalados%s\n' "$C_BOLD" "$C_RESET"
    fi
    printf '  Repo:    %s\n' "$REPO_DIR"
    if ((DRY_RUN)); then
        printf '  Backups: se crearían en %s/<timestamp>\n' "$BACKUP_ROOT"
    elif [[ -n "$BACKUP_DIR" ]]; then
        printf '  Backups: %s\n' "$BACKUP_DIR"
    elif [[ -d "$BACKUP_ROOT" ]]; then
        latest="$(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n1 || true)"
        printf '  Backups: %s (de ejecuciones anteriores)\n' "${latest:-$BACKUP_ROOT}"
    else
        printf '  Backups: ninguno (no había nada que reemplazar)\n'
    fi
    printf '\nSiguiente:\n'
    printf '  1. Si tu shell no es zsh: chsh -s /usr/bin/zsh\n'
    printf '  2. Revisa los outputs de niri (HDMI-A-1/eDP-1) en ~/.config/niri/config.kdl\n'
    printf '  3. Cierra sesión y entra en niri.\n'
    printf '  4. Si algo falla: ./install.sh --uninstall y restaura el backup.\n'
}

uninstall_all() {
    log "Eliminando enlaces que apuntan a $REPO_DIR..."
    unlink_dotfiles
    if ((DRY_RUN)); then
        printf '\nSe eliminarían los enlaces (simulación).\n'
    else
        printf '\nEnlaces eliminados.\n'
    fi
    if [[ -d "$BACKUP_ROOT" ]]; then
        printf 'Backups disponibles en: %s\n' "$BACKUP_ROOT"
        printf 'El más reciente: %s\n' "$(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d | sort | tail -n1)"
    else
        printf 'No hay backups guardados.\n'
    fi
    printf 'oh-my-zsh, paquetes y ~/.gitconfig.local no se han tocado.\n'
}

main() {
    parse_args "$@"

    if [[ "$MODE" == "uninstall" ]]; then
        uninstall_all
        exit 0
    fi

    if ((EUID == 0)); then
        die "Ejecuta el script como tu usuario normal, no como root."
    fi

    if ((INSTALL_PACKAGES)); then
        require_arch
        if ((DRY_RUN == 0)); then
            confirm "Se revisarán e instalarán paquetes de Arch/AUR. ¿Continuar?" || die "Cancelado."
        fi
        install_packages
    fi

    if ((INSTALL_OMZ)); then
        install_oh_my_zsh
    fi

    if ((LINK_FILES)); then
        ensure_git_identity
        link_dotfiles
        refresh_caches
        summary
    fi
}

main "$@"
