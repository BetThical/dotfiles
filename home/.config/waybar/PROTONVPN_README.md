# ProtonVPN Waybar Module

Módulo custom de Waybar para gestionar ProtonVPN directamente desde la barra de estado.

## 📋 Características

- **Estado en tiempo real**: Muestra si la VPN está conectada, desconectada o conectando
- **Iconos dinámicos**: Diferentes iconos según el estado
- **Click para conectar/desconectar**: Click izquierdo alterna la conexión
- **Tooltip detallado**: Muestra información completa del estado
- **Estilos CSS**: Colores específicos según el estado de la conexión
- **Dos versiones**: Bash (ligero) o Python (más funciones)

## 🔧 Requisitos

- `protonvpn` CLI instalado
- `waybar` configurado
- Acceso a línea de comandos de ProtonVPN

## 📦 Instalación

El módulo ya está configurado en tu `~/.config/waybar/config`:

```json
"custom/protonvpn": {
  "format": "{}",
  "return-type": "json",
  "exec": "~/.config/waybar/scripts/protonvpn-waybar",
  "interval": 5,
  "on-click": "~/.config/waybar/scripts/protonvpn-waybar --toggle",
  "tooltip": true
}
```

## 🎨 Estilos CSS

Los estilos ya están definidos en `style.css`:

- **Conectado** (`connected`): Verde (#8ec07c)
- **Desconectado** (`disconnected`): Rojo (#fb4934)
- **Conectando** (`connecting`): Amarillo (#fabd2f)
- **Error** (`error`): Naranja (#fe8019)

## 🚀 Uso

### Versión Bash (por defecto)
```bash
# Mostrar estado
~/.config/waybar/scripts/protonvpn-waybar

# Conectar/Desconectar
~/.config/waybar/scripts/protonvpn-waybar --toggle
```

### Versión Python (alternativa)
```bash
# Mostrar estado
~/.config/waybar/scripts/protonvpn-waybar.py

# Conectar/Desconectar
~/.config/waybar/scripts/protonvpn-waybar.py --toggle
```

Para usar la versión Python, modifica la línea `exec` en waybar config:
```json
"exec": "~/.config/waybar/scripts/protonvpn-waybar.py"
```

## 📊 Estados y Iconos

| Estado | Icono | Color |
|--------|-------|-------|
| Conectado | 󰖂 | Verde |
| Conectando | 󱠾 | Amarillo |
| Desconectado | 󰌙 | Rojo |
| Error | <span>⚠</span> | Naranja |

## 🔄 Intervalo de Actualización

El módulo se actualiza cada 5 segundos (configurable en waybar config con `"interval": 5`)

## 🛠️ Solución de Problemas

### No se conecta/desconecta
- Verifica que ProtonVPN CLI esté instalado: `which protonvpn`
- Verifica permisos de ejecución: `chmod +x ~/.config/waybar/scripts/protonvpn-waybar`
- Prueba manualmente: `protonvpn status`

### El tooltip no muestra información
- Verifica que ProtonVPN CLI responda: `protonvpn status`
- Comprueba que waybar tenga acceso a los comandos

### El módulo desaparece
- Revisa que el script tenga permisos de ejecución
- Comprueba los logs de waybar

## 📝 Configuración Avanzada

### Cambiar intervalo de actualización
En `~/.config/waybar/config`, modifica:
```json
"interval": 5  // Cambiar a segundos deseados
```

### Cambiar comando ejecutado al click
```json
"on-click": "~/.config/waybar/scripts/protonvpn-waybar --toggle"  // o comando personalizado
```

### Agregar click derecho
```json
"on-click-right": "protonvpn-cli"  // Abre la interfaz gráfica si disponible
```

## 🐛 Personalización de Estilos

Edita `~/.config/waybar/style.css`:

```css
#custom-protonvpn.connected {
    color: #8ec07c;  /* Tu color aquí */
}

#custom-protonvpn.disconnected {
    color: #fb4934;  /* Tu color aquí */
}
```

## 📚 Referencias

- [Waybar Documentation](https://github.com/Alexays/Waybar)
- [ProtonVPN CLI](https://github.com/ProtonVPN/protonvpn-cli)

## 💡 Tips

- Si quieres usar fabric/pywal para integración con tema de colores, usa `protonvpn-waybar.py`
- El timeout de conexión es de ~10 segundos
- El módulo espera 1 segundo después de togglear antes de actualizar el estado
