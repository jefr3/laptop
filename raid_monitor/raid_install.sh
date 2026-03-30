#!/bin/bash

################################################################################
# Script d'installation du monitoring RAID
################################################################################

set -e

echo "╔════════════════════════════════════════════════════════╗"
echo "║  Installation du Script RAID Monitor                   ║"
echo "╚════════════════════════════════════════════════════════╝"
echo ""

# Vérifier si sudo
if [ "$EUID" -ne 0 ]; then 
    echo "Ce script d'installation doit être exécuté avec sudo"
    echo "Réessayez avec: sudo $0"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_PATH="/usr/local/bin/raid-monitor"

echo "📦 Installation en cours..."
echo ""

# Copier le script
if [ -f "$SCRIPT_DIR/raid-rebuild-monitor.sh" ]; then
    cp "$SCRIPT_DIR/raid-rebuild-monitor.sh" "$INSTALL_PATH"
    chmod +x "$INSTALL_PATH"
    echo "✓ Script installé à: $INSTALL_PATH"
else
    echo "✗ raid-rebuild-monitor.sh non trouvé dans $SCRIPT_DIR"
    exit 1
fi

echo ""
echo "📚 Installation des dépendances..."

# Mettre à jour l'index des paquets
apt-get update > /dev/null 2>&1 || true

# mdadm
if ! command -v mdadm &> /dev/null; then
    echo "  • Installation de mdadm..."
    apt-get install -y mdadm > /dev/null 2>&1
    echo "  ✓ mdadm installé"
fi

# sysstat pour iostat
if ! command -v iostat &> /dev/null; then
    echo "  • Installation de sysstat..."
    apt-get install -y sysstat > /dev/null 2>&1
    echo "  ✓ sysstat installé"
fi

# util-linux
if ! command -v lsblk &> /dev/null; then
    echo "  • Installation de util-linux..."
    apt-get install -y util-linux > /dev/null 2>&1
    echo "  ✓ util-linux installé"
fi

echo ""
echo "✨ Installation terminée avec succès!"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📖 Utilisation:"
echo ""
echo "  Affichage unique:"
echo "    sudo raid-monitor"
echo ""
echo "  Mode continu (mise à jour toutes les 5s):"
echo "    sudo raid-monitor -w"
echo ""
echo "  Mode continu avec intervalle personnalisé:"
echo "    sudo raid-monitor -w 10"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Proposition de lancer le script
read -p "Voulez-vous exécuter le script maintenant? (o/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Oo]$ ]]; then
    raid-monitor
fi
