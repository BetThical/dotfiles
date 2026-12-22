#!/usr/bin/env bash
#
# dotfiles-sync.sh — sincroniza los dotfiles gestionados en ~/dotfiles
# con lo que hay actualmente en $HOME (~/.config/... y dotfiles del home),
# hace commit y push.
#
# Uso:
#   ~/dotfiles/dotfiles-sync.sh --status       # ver qué cambiaría y candidatos
#   ~/dotfiles/dotfiles-sync.sh --dry-run      # simular sin tocar nada
#   ~/dotfiles/dotfiles-sync.sh                # copiar, commit y push
#   ~/dotfiles/dotfiles-sync.sh --add ~/.config/foo
#
set -Eeuo pipefail

SELF_PATH="$(readlink -f -- "${BASH_SOURCE[0]}" 2>/dev/null || printf '%s' "${BASH_SOURCE[0]}")"
REPO_DIR="${DOTFILES_REPO:-$(cd -- "$(dirname -- "$SELF_PATH")" && pwd -P)}"
HOME_DIR="${HOME:?HOME no está definido}"

DRY_RUN=0
STATUS_ONLY=0
NO_PUSH=0
NO_COMMIT=0
PRUNE=0
ALLOW_SECRETS=0
MESSAGE=""
declare -a ADD_PATHS=()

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
Uso: dotfiles-sync.sh [opciones]

Sincroniza desde $HOME hacia ~/dotfiles los archivos ya gestionados por el repo
(los que están bajo home/ en Git), y opcionalmente añade configs nuevas.

Opciones:
  -n, --dry-run           Muestra lo que cambiaría sin copiar ni commitear.
      --status            Muestra diferencias, candidatos y configs no gestionadas.
      --add RUTA          Añade una config nueva (archivo o directorio) al repo.
                          Puede repetirse. Ej: --add ~/.config/swayidle
      --prune             Propaga también borrados (archivos que ya no existen en ~).
      --no-push           Hace commit pero no push.
      --no-commit         Copia al repo pero no hace commit ni push.
  -m, --message TEXTO     Mensaje de commit personalizado.
      --allow-secrets     Desactiva el escáner de secretos (no recomendado).
  -h, --help              Muestra esta ayuda.

Nunca añade automáticamente archivos nuevos sueltos dentro de un directorio ya
gestionado: los lista como candidatos para que uses --add si procede.
EOF
}

parse_args() {
    while (($#)); do
        case "$1" in
            -n|--dry-run)     DRY_RUN=1 ;;
            --status)         STATUS_ONLY=1; DRY_RUN=1 ;;
            --add)
                (($# >= 2)) || die "--add necesita una ruta"
                ADD_PATHS+=("$2"); shift ;;
            --add=*)          ADD_PATHS+=("${1#--add=}") ;;
            --prune)          PRUNE=1 ;;
            --no-push)        NO_PUSH=1 ;;
            --no-commit)      NO_COMMIT=1 ;;
            --allow-secrets)  ALLOW_SECRETS=1 ;;
            -m|--message)
                (($# >= 2)) || die "$1 necesita un texto"
                MESSAGE="$2"; shift ;;
            --message=*)      MESSAGE="${1#--message=}" ;;
            -h|--help)        usage; exit 0 ;;
            *)                die "Opción desconocida: $1 (usa --help)" ;;
        esac
        shift
    done
}

# ---------------------------------------------------------------------------
# Filtros y seguridad
# ---------------------------------------------------------------------------

is_noise_path() {
    local rel="$1" base="${1##*/}"

    case "$rel" in
        */.git|*/.git/*|.git|.git/*) return 0 ;;
        */node_modules|*/node_modules/*) return 0 ;;
        */__pycache__|*/__pycache__/*) return 0 ;;
        */.cache|*/.cache/*|*/.venv|*/.venv/*|*/venv|*/venv/*) return 0 ;;
    esac

    case "$base" in
        .DS_Store|*.bak|*.bak.*|*.orig|*.rej|*.old|*.old.*|*.swp|*.swo|*~) return 0 ;;
        auth.json|service.json|hosts.yml|.env|.env.*|.git-credentials|.netrc) return 0 ;;
        *.pem|*.key|*.crt|*.p12|*.pfx|id_rsa*|id_ed25519*|*_rsa) return 0 ;;
    esac

    return 1
}

is_protected_rel() {
    local rel="$1"

    case "$rel" in
        # La identidad Git vive en ~/.gitconfig.local (ver README / install.sh).
        .gitconfig) return 0 ;;
        .ssh/*|.gnupg/*) return 0 ;;
        .config/gh/*|.config/glab-cli/*) return 0 ;;
    esac

    return 1
}

looks_secret_file() {
    local file="$1"
    [[ -f "$file" && -r "$file" ]] || return 1

    # Solo texto; ignoramos binarios.
    grep -Iq . -- "$file" 2>/dev/null || return 1

    grep -Eq --binary-files=without-match -- \
        '-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|glpat-[A-Za-z0-9_-]{20,}|sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{35}' \
        "$file"
}

is_git_ignored() {
    GIT_LITERAL_PATHSPECS=1 git -C "$REPO_DIR" check-ignore --no-index -q -- "$1" 2>/dev/null
}

# ---------------------------------------------------------------------------
# Recolección de cambios
# ---------------------------------------------------------------------------

declare -a PENDING_SRC=()
declare -a PENDING_DST=()
declare -a PENDING_REL=()   # ruta relativa al repo, p.ej. home/.config/niri/config.kdl
declare -a CHANGED=()       # rutas repo-relativas que se copiarán/borrarán
declare -a SECRET_HITS=()
declare -a CANDIDATES=()    # rutas repo-relativas nuevas en dirs gestionados
declare -a UNMANAGED=()     # entradas top-level de ~/.config no gestionadas
declare -a MISSING=()       # archivos gestionados que faltan en ~
declare -a SKIPPED=()       # avisos (symlinks, protegidos...)

queue_live_file() {
    local live="$1" repo_rel="$2"

    if [[ ! -e "$live" ]]; then
        MISSING+=("$repo_rel")
        return 0
    fi

    local rel="${repo_rel#home/}"
    if is_protected_rel "$rel" || is_noise_path "$rel"; then
        SKIPPED+=("protegido/ignorado: ~/$rel")
        return 0
    fi

    if looks_secret_file "$live" && ((!ALLOW_SECRETS)); then
        SECRET_HITS+=("~/$rel")
        return 0
    fi

    local dst="$REPO_DIR/$repo_rel"
    if [[ ! -f "$dst" ]] || ! cmp -s -- "$live" "$dst"; then
        PENDING_SRC+=("$live")
        PENDING_DST+=("$dst")
        PENDING_REL+=("$repo_rel")
        CHANGED+=("$repo_rel")
    fi
}

collect_tracked_changes() {
    local repo_rel rel live dst

    while IFS= read -r -d '' repo_rel; do
        rel="${repo_rel#home/}"
        live="$HOME_DIR/$rel"
        dst="$REPO_DIR/$repo_rel"

        # ~/.config/niri -> repo/home/.config/niri (instalado con install.sh)
        if [[ -L "$live" ]] || { [[ -L "$(dirname -- "$live")" ]] && [[ "$(readlink -f -- "$live" 2>/dev/null || true)" == "$(readlink -f -- "$dst" 2>/dev/null || true)" ]]; }; then
            if [[ "$(readlink -f -- "$live" 2>/dev/null || true)" == "$(readlink -f -- "$dst" 2>/dev/null || true)" ]]; then
                continue
            fi
            SKIPPED+=("symlink: ~/$rel")
            continue
        fi

        if [[ ! -e "$live" ]]; then
            if [[ -e "$dst" ]]; then
                if ((PRUNE)); then
                    CHANGED+=("$repo_rel")
                    PENDING_REL+=("$repo_rel")
                    PENDING_SRC+=("")   # marca de borrado
                    PENDING_DST+=("$dst")
                else
                    MISSING+=("$repo_rel")
                fi
            fi
            continue
        fi

        if [[ -d "$live" ]]; then
            SKIPPED+=("directorio inesperado donde el repo espera archivo: ~/$rel")
            continue
        fi

        queue_live_file "$live" "$repo_rel"
    done < <(git -C "$REPO_DIR" ls-files -z -- home)
}

collect_candidates() {
    local -A managed_dirs=()
    local repo_rel rel rest top

    while IFS= read -r -d '' repo_rel; do
        rel="${repo_rel#home/}"
        if [[ "$rel" == .config/* ]]; then
            rest="${rel#.config/}"
            top="${rest%%/*}"
            [[ "$rest" == */* ]] && managed_dirs["$top"]=1
        fi
    done < <(git -C "$REPO_DIR" ls-files -z -- home)

    # 1) Archivos nuevos (no versionados) dentro de directorios ya gestionados.
    local top_name live_dir f sub repo_new
    if ((${#managed_dirs[@]})); then
    while IFS= read -r top_name; do
        [[ -n "$top_name" ]] || continue
        live_dir="$HOME_DIR/.config/$top_name"
        [[ -d "$live_dir" && ! -L "$live_dir" ]] || continue

        while IFS= read -r -d '' f; do
            sub="${f#"$HOME_DIR"/}"
            repo_new="home/$sub"

            [[ -e "$REPO_DIR/$repo_new" ]] && continue
            is_noise_path "$sub" && continue
            is_git_ignored "$repo_new" && continue

            # Evitar binarios grandes y archivos con pinta de secreto.
            local size
            size="$(stat -c %s -- "$f" 2>/dev/null || echo 0)"
            (( size > 1048576 )) && continue
            looks_secret_file "$f" && continue

            CANDIDATES+=("$repo_new")
        done < <(
            find "$live_dir" \
                \( -name .git -o -name node_modules -o -name __pycache__ -o -name .cache \
                   -o -name .venv -o -name venv -o -name '*.old' \) -prune -o \
                -type d -exec test -e '{}/.git' \; -prune -o \
                -type f -print0 2>/dev/null
        )
    done < <(printf '%s\n' "${!managed_dirs[@]}" | sort)
    fi

    # 2) Entradas top-level de ~/.config que no están en el repo.
    local entry name
    while IFS= read -r -d '' entry; do
        name="${entry##*/}"
        [[ -e "$REPO_DIR/home/.config/$name" ]] && continue
        is_noise_path ".config/$name" && continue
        UNMANAGED+=("$name")
    done < <(find "$HOME_DIR/.config" -mindepth 1 -maxdepth 1 -print0 2>/dev/null | sort -z)
}

print_report() {
    local verbose="$1" p label

    if ((${#CHANGED[@]})); then
        log "Cambios detectados (${#CHANGED[@]}):"
        for p in "${CHANGED[@]}"; do
            rel="${p#home/}"
            if [[ -f "$HOME_DIR/$rel" ]]; then
                printf '    M  ~/%s\n' "$rel"
            else
                printf '    D  ~/%s\n' "$rel"
            fi
        done
    else
        ok "No hay cambios en archivos ya gestionados."
    fi

    if ((${#SECRET_HITS[@]})); then
        warn "Posibles secretos detectados (NO se copian):"
        for p in "${SECRET_HITS[@]}"; do
            printf '    !  %s\n' "$p" >&2
        done
    fi

    if ((${#CANDIDATES[@]})); then
        log "Archivos nuevos candidatos en directorios gestionados (${#CANDIDATES[@]}):"
        local shown=0
        for p in "${CANDIDATES[@]}"; do
            ((shown >= 40)) && { printf '    ... y %d más (usa --status para verlos)\n' "$((${#CANDIDATES[@]} - shown))"; break; }
            ((shown++))
            printf '    +  ~/%s   (añadir: dotfiles-sync --add ~/%s)\n' "${p#home/}" "${p#home/}"
        done
    fi

    if ((verbose)) && ((${#MISSING[@]})); then
        log "En el repo pero no en ~ (no se borran sin --prune) (${#MISSING[@]}):"
        for p in "${MISSING[@]}"; do
            printf '    ?  %s\n' "${p#home/}"
        done
    fi

    if ((verbose)) && ((${#SKIPPED[@]})); then
        log "Omitidos (${#SKIPPED[@]}):"
        for p in "${SKIPPED[@]}"; do
            printf '    -  %s\n' "$p"
        done
    fi

    if ((verbose)) && ((${#UNMANAGED[@]})); then
        log "Entradas de ~/.config no gestionadas (${#UNMANAGED[@]}):"
        for p in "${UNMANAGED[@]}"; do
            printf '    ·  ~/.config/%s\n' "$p"
        done
    elif ((${#UNMANAGED[@]})); then
        printf '  (%d entradas de ~/.config no gestionadas; usa --status para verlas)\n' "${#UNMANAGED[@]}"
    fi

    if ((${#SECRET_HITS[@]})); then
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------------------
# --add: añadir configs nuevas
# ---------------------------------------------------------------------------

normalize_add_path() {
    local input="$1" p

    p="${input/#\~/$HOME_DIR}"
    if [[ "$p" != /* ]]; then
        if [[ -e "$HOME_DIR/$p" ]]; then
            p="$HOME_DIR/$p"
        else
            p="$PWD/$p"
        fi
    fi

    p="$(realpath -m -- "$p")"

    case "$p" in
        "$HOME_DIR"/*) ;;
        *) die "La ruta debe estar dentro de \$HOME: $input" ;;
    esac

    [[ -e "$p" ]] || die "No existe: $input"

    local rel="${p#"$HOME_DIR"/}"
    case "$rel" in
        .config/*|.[!.]*)
            [[ "$rel" != ".config" ]] || die "No se puede añadir ~/.config entero" ;;
        *)
            die "Solo se añaden dotfiles (bajo ~/.config/ o ~/.archivo): $input" ;;
    esac

    if [[ "$rel" == .ssh/* || "$rel" == .gnupg/* || "$rel" == .config/gh/* || "$rel" == .config/glab-cli/* ]]; then
        die "Ruta protegida (secretos): $input"
    fi

    printf '%s' "$p"
}

queue_add_one() {
    local live="$1" repo_rel="$2" rel="${2#home/}" dst="$REPO_DIR/$2"

    if is_noise_path "$rel" || is_protected_rel "$rel"; then
        SKIPPED+=("protegido/ignorado: ~/$rel")
        return 0
    fi
    is_git_ignored "$repo_rel" && { SKIPPED+=("ignorado por .gitignore: $rel"); return 0; }

    if [[ -L "$live" ]]; then
        SKIPPED+=("symlink: ~/$rel")
        return 0
    fi

    if looks_secret_file "$live" && ((!ALLOW_SECRETS)); then
        SECRET_HITS+=("~/$rel")
        return 0
    fi

    if [[ ! -f "$dst" ]] || ! cmp -s -- "$live" "$dst"; then
        PENDING_SRC+=("$live")
        PENDING_DST+=("$dst")
        PENDING_REL+=("$repo_rel")
        CHANGED+=("$repo_rel")
    fi
}

collect_additions() {
    local input live rel sub f size repo_rel

    for input in "${ADD_PATHS[@]}"; do
        live="$(normalize_add_path "$input")"
        rel="${live#"$HOME_DIR"/}"

        if [[ -f "$live" ]]; then
            local size
            size="$(stat -c %s -- "$live" 2>/dev/null || echo 0)"
            if ((size > 1048576)); then
                die "Archivo demasiado grande (>1 MiB): $input"
            fi
            queue_add_one "$live" "home/$rel"
        elif [[ -d "$live" ]]; then
            while IFS= read -r -d '' f; do
                sub="${f#"$HOME_DIR"/}"
                repo_rel="home/$sub"
                size="$(stat -c %s -- "$f" 2>/dev/null || echo 0)"
                if ((size > 1048576)); then
                    SKIPPED+=("demasiado grande (>1 MiB): ~/$sub")
                    continue
                fi
                queue_add_one "$f" "$repo_rel"
            done < <(
                find "$live" \
                    \( -name .git -o -name node_modules -o -name __pycache__ -o -name .cache \
                       -o -name .venv -o -name venv -o -name '*.old' \) -prune -o \
                    -type d -exec test -e '{}/.git' \; -prune -o \
                    -type f -print0 2>/dev/null
            )
        else
            die "No es un archivo ni un directorio: $input"
        fi
    done
}

# ---------------------------------------------------------------------------
# Aplicar cambios, commit y push
# ---------------------------------------------------------------------------

apply_copies() {
    local i src dst

    for i in "${!PENDING_REL[@]}"; do
        src="${PENDING_SRC[$i]}"
        dst="${PENDING_DST[$i]}"

        if [[ -z "$src" ]]; then
            # Borrado (--prune)
            [[ -e "$dst" ]] && rm -f -- "$dst"
        else
            mkdir -p -- "$(dirname -- "$dst")"
            cp --preserve=mode -- "$src" "$dst"
        fi
    done
}

build_commit_message() {
    if [[ -n "$MESSAGE" ]]; then
        printf '%s' "$MESSAGE"
        return 0
    fi

    local -A seen=()
    local p rel rest label
    local -a labels=()

    for p in "${CHANGED[@]}"; do
        rel="${p#home/}"
        case "$rel" in
            .config/*)
                rest="${rel#.config/}"
                if [[ "$rest" == */* ]]; then
                    label="${rest%%/*}"
                else
                    label="$rest"
                fi
                ;;
            *) label="$rel" ;;
        esac
        if [[ -z "${seen[$label]:-}" ]]; then
            seen["$label"]=1
            labels+=("$label")
        fi
    done

    local joined="" count=0 max=5
    local -a sorted=()
    mapfile -t sorted < <(printf '%s\n' "${labels[@]}" | sort)
    for label in "${sorted[@]}"; do
        ((count++))
        if ((count > max)); then
            joined+=", ..."
            break
        fi
        [[ -n "$joined" ]] && joined+=", "
        joined+="$label"
    done

    printf 'Sync dotfiles: %s' "$joined"
}

commit_and_push() {
    local p msg hash

    if ((${#CHANGED[@]} == 0)); then
        return 0
    fi

    if ! git -C "$REPO_DIR" diff --cached --quiet; then
        die "El repo ya tiene cambios preparados (staged). Haz commit/limpia el índice antes de usar dotfiles-sync."
    fi

    for p in "${CHANGED[@]}"; do
        GIT_LITERAL_PATHSPECS=1 git -C "$REPO_DIR" add -A -- "$p"
    done

    if git -C "$REPO_DIR" diff --cached --quiet; then
        ok "Nada que commitear (Git no detecta diferencias)."
        return 0
    fi

    msg="$(build_commit_message)"
    git -C "$REPO_DIR" commit -q -m "$msg"
    hash="$(git -C "$REPO_DIR" rev-parse --short HEAD)"
    ok "Commit $hash: $msg"

    if ((NO_PUSH)); then
        ok "Push omitido (--no-push)."
        return 0
    fi

    log "Haciendo push a origin..."
    if git -C "$REPO_DIR" push origin HEAD; then
        ok "Push completado."
    else
        warn "No se pudo hacer push. El commit $hash queda en local."
        return 1
    fi
}

check_repo() {
    git -C "$REPO_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
        || die "No es un repositorio Git: $REPO_DIR"
    git -C "$REPO_DIR" remote get-url origin >/dev/null 2>&1 \
        || die "El repo no tiene remoto 'origin': $REPO_DIR"
}

main() {
    parse_args "$@"

    check_repo

    collect_candidates

    if ((${#ADD_PATHS[@]})); then
        collect_additions
        if ((DRY_RUN)); then
            print_report 0 || true
            [[ $STATUS_ONLY -eq 0 ]] && log "Simulación (--dry-run): no se ha modificado nada."
            (( ${#SECRET_HITS[@]} == 0 ))
            return
        fi
        if ! print_report 0; then
            die "Se han detectado posibles secretos. No se ha modificado nada."
        fi
        if ((${#CHANGED[@]} == 0)); then
            ok "Sin cambios que aplicar."
            return 0
        fi
        apply_copies
        ok "Copiados ${#CHANGED[@]} archivos al repo."
        if ((NO_COMMIT)); then
            ok "Commit y push omitidos (--no-commit)."
            return 0
        fi
        commit_and_push
        return
    fi

    collect_tracked_changes

    if ((DRY_RUN)); then
        print_report "$STATUS_ONLY" || true
        if ((STATUS_ONLY)); then
            :
        else
            log "Simulación (--dry-run): no se ha modificado nada."
        fi
        (( ${#SECRET_HITS[@]} == 0 ))
        return
    fi

    if ! print_report 0; then
        die "Se han detectado posibles secretos. No se ha modificado nada."
    fi

    if ((${#CHANGED[@]} == 0)); then
        return 0
    fi

    apply_copies
    ok "Sincronizados ${#CHANGED[@]} archivos en $REPO_DIR."

    if ((NO_COMMIT)); then
        ok "Commit y push omitidos (--no-commit)."
        return 0
    fi

    commit_and_push
}

main "$@"
