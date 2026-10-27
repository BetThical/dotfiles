#!/usr/bin/env python3
"""
ProtonVPN Waybar Widget with Fabric Integration
Provides enhanced VPN status display and control with color theming support
"""

import subprocess
import json
import sys
import os
from typing import Optional, Dict, Tuple

class ProtonVPNWidget:
    def __init__(self):
        self.protonvpn_bin = self._find_protonvpn()
        self.cache_file = os.path.expanduser("~/.cache/protonvpn_status")

    def _find_protonvpn(self) -> Optional[str]:
        """Find ProtonVPN CLI binary"""
        try:
            result = subprocess.run(
                ["which", "protonvpn"],
                capture_output=True,
                text=True,
                check=False
            )
            if result.returncode == 0:
                return result.stdout.strip()
        except Exception:
            pass
        return None

    def get_status(self) -> str:
        """Get raw status from ProtonVPN CLI"""
        if not self.protonvpn_bin:
            return "error"
        
        try:
            result = subprocess.run(
                [self.protonvpn_bin, "status"],
                capture_output=True,
                text=True,
                timeout=5
            )
            return result.stdout + result.stderr
        except subprocess.TimeoutExpired:
            return "timeout"
        except Exception as e:
            return f"error: {str(e)}"

    def classify_status(self, raw_status: str) -> str:
        """Classify VPN status"""
        lower = raw_status.lower()
        
        if "connected" in lower:
            return "connected"
        elif "connecting" in lower or "initializing" in lower:
            return "connecting"
        elif "disconnected" in lower or "not connected" in lower:
            return "disconnected"
        else:
            return "error"

    def get_icon(self, status: str) -> str:
        """Get icon for status"""
        icons = {
            "connected": "󰖂",
            "connecting": "󱠾",
            "disconnected": "󰌙",
            "error": ""
        }
        return icons.get(status, "")

    def get_tooltip(self, raw_status: str) -> str:
        """Generate tooltip with enhanced information"""
        lines = raw_status.strip().split('\n')
        tooltip_lines = [line.strip() for line in lines if line.strip()]
        
        if not tooltip_lines:
            return "ProtonVPN status unavailable"
        
        return "\n".join(tooltip_lines[:5])

    def print_json(self, text: str, tooltip: str, class_name: str) -> None:
        """Print JSON output for waybar"""
        output = {
            "text": text,
            "tooltip": tooltip,
            "class": class_name
        }
        print(json.dumps(output))

    def toggle(self) -> None:
        """Toggle VPN connection"""
        if not self.protonvpn_bin:
            self.print_json(
                " VPN",
                "ProtonVPN CLI not found",
                "error"
            )
            return

        raw_status = self.get_status()
        status = self.classify_status(raw_status)

        try:
            if status == "connected":
                subprocess.run(
                    [self.protonvpn_bin, "disconnect"],
                    capture_output=True,
                    timeout=10
                )
            else:
                subprocess.run(
                    [self.protonvpn_bin, "connect"],
                    capture_output=True,
                    timeout=10
                )
            
            import time
            time.sleep(1)
            
            raw_status = self.get_status()
            status = self.classify_status(raw_status)
            
            icon = self.get_icon(status)
            tooltip = self.get_tooltip(raw_status)
            
            self.print_json(
                f"{icon} VPN",
                tooltip,
                status
            )
        except Exception as e:
            self.print_json(
                " VPN",
                f"Error: {str(e)}",
                "error"
            )

    def display(self) -> None:
        """Display current VPN status"""
        if not self.protonvpn_bin:
            self.print_json(
                " VPN",
                "ProtonVPN CLI not found",
                "error"
            )
            return

        raw_status = self.get_status()
        status = self.classify_status(raw_status)
        icon = self.get_icon(status)
        tooltip = self.get_tooltip(raw_status)

        self.print_json(
            f"{icon} VPN",
            tooltip,
            status
        )

def main():
    widget = ProtonVPNWidget()
    
    if len(sys.argv) > 1 and sys.argv[1] == "--toggle":
        widget.toggle()
    else:
        widget.display()

if __name__ == "__main__":
    main()
