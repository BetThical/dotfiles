# Dotfiles de BetThical

Configuración personal de Arch Linux + **niri** (Wayland), con zsh, waybar,
fuzzel, mako, kitty/alacritty, Neovim y el tema **Gruvbox Material Dark**.

El repo incluye los temas, las fuentes con licencia libre y el resto de la
configuración que uso, no solo los archivos de texto. Las fuentes propietarias
(SF Pro Display, de Apple) no se redistribuyen.

## Instalación rápida

```bash
cd ~/dotfiles

# 1. Ver qué haría, sin tocar nada
./install.sh --dry-run

# 2. Instalar entorno + paquetes + enlaces
./install.sh

# Si ya tienes los paquetes y solo quieres los archivos:
./install.sh --links-only
```

`install.sh` hace backups de cualquier archivo que vaya a reemplazar en
`~/.dotfiles-backup/<fecha>/` antes de crear los enlaces.

## Requisitos

- Arch Linux (o derivada con `pacman`).
- Ejecutarlo como usuario normal (no root).
- `sudo` y conexión a internet si se instalan paquetes.
- Sistema actualizado (`sudo pacman -Syu`) para evitar errores 404 y compilar AUR.
- `base-devel` + `git` para compilar `yay-bin` si no tienes `yay`/`paru`.

## Opciones del instalador

| Opción | Qué hace |
|---|---|
| `--dry-run` | Muestra el plan sin modificar nada. |
| `-y`, `--yes` | No pide confirmación. |
| `--links-only` | Solo enlaces simbólicos; no instala paquetes ni oh-my-zsh. |
| `--packages-only` | Solo paquetes; no crea enlaces. |
| `--no-packages` | No instala paquetes. |
| `--no-aur` | No instala paquetes de AUR. |
| `--extras` | Instala `packages/extras.txt` (juegos, VirtualBox, impresora, rofi/hypr...). |
| `--no-oh-my-zsh` | No instala oh-my-zsh. |
| `--uninstall` | Borra los enlaces que apuntan a este repo. Los backups se conservan. |

También puedes pasar la identidad de Git sin prompts:

```bash
GIT_NAME="Tu Nombre" GIT_EMAIL="tu@email" ./install.sh
```

## Sincronizar cambios (`dotfiles-sync.sh`)

`dotfiles-sync.sh` copia los cambios de los archivos ya gestionados en
`~/dotfiles/home/` (desde `~/.config/...` y los dotfiles del home), hace commit
y push a `origin`. Solo toca rutas que ya están versionadas en el repo; los
archivos nuevos dentro de directorios gestionados aparecen como candidatos para
añadirlos con `--add`.

```bash
# Ver qué cambiaría y qué archivos nuevos son candidatos
./dotfiles-sync.sh --status

# Simular sin copiar ni commitear
./dotfiles-sync.sh --dry-run

# Copiar cambios, commit y push (lo normal)
./dotfiles-sync.sh

# Añadir una config nueva (archivo o directorio) y subirla
./dotfiles-sync.sh --add ~/.config/swayidle

# Solo commit local, sin push
./dotfiles-sync.sh --no-push
```

En `~/.local/bin/dotfiles-sync` hay un enlace al script para ejecutarlo desde
cualquier sitio. El script omite secretos (`auth.json`, `service.json`, claves,
tokens...), ignora `.gitconfig` (la identidad vive en `~/.gitconfig.local`) y no
borra archivos del repo que falten en `~` salvo que pases `--prune`.

## Estructura

```text
dotfiles/
├── install.sh
├── dotfiles-sync.sh
├── packages/
│   ├── pacman.txt       # paquetes oficiales del entorno + apps
│   ├── aur.txt          # paquetes de AUR
│   ├── extras.txt       # juegos, VirtualBox, impresora, rofi/hypr... (opcional)
│   └── system.txt       # kernel/NVIDIA/GRUB: NO se instalan automáticamente
├── home/                # se enlaza dentro de ~
│   ├── .zshrc, .zshenv, .bashrc, .profile
│   ├── .gitconfig
│   ├── .gtkrc-2.0
│   └── .config/
│       ├── niri/
│       ├── waybar/
│       ├── fuzzel/
│       ├── mako/
│       ├── kitty/
│       ├── alacritty/
│       ├── nvim/
│       ├── hypr/         # configuración heredada de Hyprland
│       ├── rofi/         # launcher heredado (el activo es fuzzel)
│       ├── swaync/       # alternativa a mako
│       ├── gtk-3.0/, gtk-4.0/, xsettingsd/
│       ├── btop/, htop/, zathura/
│       ├── starship.toml
│       └── themes/       # tema de kitty
└── assets/
    ├── fonts/
    │   ├── JetBrainsMonoNerdFont/   # 10 variantes usadas + OFL
    │   └── ComicNeue/
    ├── themes/
    │   ├── Gruvbox-Material-Dark/
    │   └── Gruvbox-Material-Dark-HIDPI/
    ├── icons/
    │   └── Gruvbox-Material-Dark/
    └── wallpapers/
        └── mundo_ardiendo.png
```

Tamaño aproximado: **45 MB** de archivos (el repo con `.git` ronda los 63 MB).

## Qué instala

### Paquetes

- **Entorno**: niri, hyprland, waybar, fuzzel, mako, swaync, swaybg, swaylock,
  kitty, alacritty, neovim, btop, htop, starship, fuentes de Adwaita,
  Papirus, PipeWire, portales XDG, red, Bluetooth, etc.
- **Apps**: Discord, Signal, Thunderbird, KeepassXC, LibreOffice, Zathura,
  navegadores, herramientas de desarrollo, Docker, PostgreSQL, JDKs, Go, etc.
- **AUR**: firefox-bin, helium-browser-bin, Visual Studio Code, opencode,
  localsend, pwvucontrol, clips.
- **Extras opcionales** (`--extras`): Steam, Lutris, Wine, VirtualBox,
  impresora Canon, Jellyfin, rofi, hyprlock/hypridle/hyprpaper, etc.

Revisa y edita `packages/*.txt` antes de usar el script en otro equipo.
Los paquetes de kernel, NVIDIA, GRUB y firmware están solo documentados en
`packages/system.txt` porque dependen del hardware.

### Fuentes

Se enlazan en `~/.local/share/fonts` y se ejecuta `fc-cache -f`:

- **JetBrainsMono Nerd Font** y **JetBrainsMono Nerd Font Mono**
  (Regular, Bold, Italic, BoldItalic, ExtraBold, ExtraBoldItalic).
- **Comic Neue**.
- **SF Pro Display** (Regular/Bold), usada por `hyprlock`: **no incluida** en
  el repositorio por ser una fuente propietaria de Apple. Si ya la tienes,
  puedes colocarla en `assets/fonts/SFProDisplay/` (esa carpeta está ignorada
  por Git) y el instalador la enlazará igualmente.

### Temas y assets

- Tema GTK **Gruvbox-Material-Dark** y su variante HIDPI en `~/.themes`.
- Tema de iconos `Gruvbox-Material-Dark` en `~/.local/share/icons`.
- Tema de kitty en `~/.config/themes/kitty_gruvbox_theme`.
- Tema de Alacritty `gruvbox_dark.toml`.
- Wallpaper `mundo_ardiendo.png` en `~/Pictures`.
- Iconos Papirus y fuentes Adwaita vienen de los paquetes oficiales.

## Notas de uso

- **Monitor**: `~/.config/niri/config.kdl` define `HDMI-A-1` y `eDP-1`.
  Ajusta los outputs con `niri msg outputs` si tu equipo cambia.
- **Notificaciones**: el entorno usa **mako** (se lanza desde niri). También
  está la config de **swaync** como alternativa; no ejecutes ambos a la vez.
- **Launcher**: el activo es **fuzzel** (`Mod+D`). La config de rofi se conserva
  como legado y solo se instala con `--extras`.
- **Git**: la identidad no está en el repo. `install.sh` crea
  `~/.gitconfig.local` a partir de tu configuración actual o te la pregunta.
- **Waybar**: se ha omitido el binario `protoncheck` (9 MB) de
  `~/.config/waybar/scripts`; el módulo ProtonVPN no está activo. El resto de
  scripts y temas están incluidos.
- **Hyprland**: se incluyen sus configs y las fuentes de hyprlock, pero la
  sesión activa es niri.
- **Wallpaper**: niri lanza `swaybg`; si usas Hyprland, `hyprpaper.conf`
  apunta al mismo archivo.

## Lo que NO se copia (a propósito)

- `~/.ssh`, `~/.gnupg`, tokens de `gh`/`glab`.
- `~/.config/opencode/service.json` y credenciales de MCP.
- Perfiles de navegador, historiales de shell, `.wakatime.cfg`.
- Configs de apps que dependen de datos locales (Spicetify, VS Code,
  Discord, navegadores...).
- `~/.config/systemd/user` con servicios de proyectos personales
  (`ig-stats`, PostgreSQL local, etc.).
- La foto personal usada por una plantilla de rofi.
- Cachés, `node_modules`, binarios grandes y repos clonados dentro de configs.

Si publicas esto, revisa antes `git status` y no añadas los archivos anteriores.

## Desinstalar

```bash
./install.sh --uninstall
```

Elimina solo los enlaces que apuntan a `~/dotfiles`. Los backups quedan en
`~/.dotfiles-backup/`; puedes restaurarlos manualmente. No borra paquetes ni
`~/.oh-my-zsh` ni `~/.gitconfig.local`.

## Licencias

- La configuración es de uso personal; no hay una licencia única para el repo.
- **JetBrains Mono**: SIL Open Font License (incluida en
  `assets/fonts/JetBrainsMonoNerdFont/OFL.txt`).
- **Comic Neue**: SIL Open Font License.
- **Gruvbox Material Dark**: consulta `COPYING` dentro del tema.
- **Kitty Gruvbox theme**: consulta `LICENSE` en
  `~/.config/themes/kitty_gruvbox_theme/`.
- **Alacritty theme**: licencia incluida en
  `~/.config/alacritty/themes/LICENSE`.
- **SF Pro Display**: propietaria de Apple; no incluida ni redistribuida en
  este repositorio.
