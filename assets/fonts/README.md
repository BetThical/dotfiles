# Fuentes incluidas

- `JetBrainsMonoNerdFont/`: JetBrains Mono Nerd Font (Regular/Bold/Italic/
  BoldItalic y variantes Mono, incluidas ExtraBold para kitty).
  Licencia SIL Open Font License en `OFL.txt`.
  Origen: https://github.com/ryanoasis/nerd-fonts
- `ComicNeue/`: Comic Neue Regular/Bold.
  Licencia SIL Open Font License.
  Origen: https://comicneue.com/
- `SFProDisplay/`: no incluida en el repositorio público. Es una fuente
  propietaria de Apple (usada por `hyprlock`): **no redistribuir**. Si la
  tienes, colócala en esta carpeta (está ignorada por Git) y el instalador
  la enlazará en `~/.local/share/fonts`.

El instalador enlaza estas carpetas en `~/.local/share/fonts` y ejecuta
`fc-cache -f`.
