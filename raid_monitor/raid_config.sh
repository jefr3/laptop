#!/bin/bash

################################################################################
# Script de Configuration pour RAID Monitor
# Permet de personnaliser les seuils d'alerte et autres paramètres
################################################################################

CONFIG_DIR="${HOME}/.config/raid-monitor"
CONFIG_FILE="${CONFIG_DIR}/config.conf"

# Créer les répertoires
mkdir -p "$CONFIG_DIR"

# Configuration par défaut
create_default_config() {
    cat > "$CONFIG_FILE" << 'EOF'
################################################################################
# Configuration RAID Monitor
################################################################################

# Seuils d'alerte disque
DISK_USAGE_WARNING=75       # % - Affichage en jaune
DISK_USAGE_CRITICAL=90      # % - Affichage en rouge

# Températures (si disponible)
TEMP_WARNING=50             # °C - Affichage en jaune
TEMP_CRITICAL=65            # °C - Affichage en rouge

# I/O
IO_STATS_INTERVAL=1         # secondes entre les mesures iostat
SHOW_IO_STATS=true          # afficher les statistiques I/O

# Rebuild
SHOW_REBUILD_TIME=true      # afficher le temps estimé du rebuild
SHOW_REBUILD_SPEED=true     # afficher la vitesse du rebuild

# Logs Kernel
KERNEL_LOG_LOOKBACK=30      # minutes - combien de temps en arrière chercher les logs
SHOW_KERNEL_ERRORS=true     # afficher les erreurs kernel
SHOW_KERNEL_WARNINGS=true   # afficher les avertissements kernel

# Notifications
ENABLE_ALERTS=false         # activer les alertes (ex: email, slack)
ALERT_ON_CRITICAL=true      # alerter sur état critique
ALERT_ON_NEW_ERRORS=true    # alerter sur nouvelles erreurs

# Format de sortie
COLOR_OUTPUT=true           # utiliser les couleurs
SHOW_ASCII_BARS=true        # afficher des barres ASCII pour la progression
COMPACT_MODE=false          # mode compact (moins de détails)

# Fichiers de log
ENABLE_LOGGING=false        # enregistrer la sortie
LOG_DIR="/var/log/raid-monitor"
LOG_ROTATION_DAYS=7         # supprimer les logs plus vieux que N jours

# Refresh automatique
AUTO_REFRESH=false          # actualisation automatique
REFRESH_INTERVAL=5          # secondes
MAX_REFRESH_DURATION=3600   # durée max du refresh automatique en secondes (0=infini)

################################################################################
# Paramètres avancés
################################################################################

# Exclure certains disques du monitoring
# EXCLUDE_DISKS="sdc sdd"

# Monitorer seulement certains RAID
# MONITOR_RAIDS="/dev/md0 /dev/md1"

# Commandes personnalisées
# PRE_CHECK_COMMAND="/usr/local/bin/custom-pre-check.sh"
# POST_ERROR_COMMAND="/usr/local/bin/alert-on-error.sh"

EOF
    echo "✓ Configuration par défaut créée: $CONFIG_FILE"
}

# Afficher la configuration
show_config() {
    if [ ! -f "$CONFIG_FILE" ]; then
        echo "✗ Fichier de configuration non trouvé"
        return 1
    fi
    
    echo "Fichier de configuration: $CONFIG_FILE"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    cat "$CONFIG_FILE"
}

# Éditer la configuration
edit_config() {
    if [ ! -f "$CONFIG_FILE" ]; then
        create_default_config
    fi
    
    editor="${EDITOR:-nano}"
    if ! command -v "$editor" &> /dev/null; then
        editor="vi"
    fi
    
    echo "Édition de $CONFIG_FILE avec $editor..."
    "$editor" "$CONFIG_FILE"
}

# Valider la configuration
validate_config() {
    if [ ! -f "$CONFIG_FILE" ]; then
        echo "✗ Fichier de configuration non trouvé"
        return 1
    fi
    
    echo "Validation de la configuration..."
    
    # Vérifier la syntaxe bash
    bash -n "$CONFIG_FILE" 2>&1 && echo "✓ Syntaxe valide" || return 1
    
    # Sourcer et vérifier les variables
    source "$CONFIG_FILE" 2>&1
    
    echo "✓ Configuration valide"
    echo ""
    echo "Paramètres chargés:"
    echo "  • Seuil disque (avertissement): ${DISK_USAGE_WARNING}%"
    echo "  • Seuil disque (critique): ${DISK_USAGE_CRITICAL}%"
    echo "  • Seuil température (avertissement): ${TEMP_WARNING}°C"
    echo "  • Seuil température (critique): ${TEMP_CRITICAL}°C"
    echo "  • Montrer les stats I/O: ${SHOW_IO_STATS}"
    echo "  • Activer les alertes: ${ENABLE_ALERTS}"
    echo "  • Enregistrement: ${ENABLE_LOGGING}"
}

# Réinitialiser à la configuration par défaut
reset_config() {
    if [ -f "$CONFIG_FILE" ]; then
        echo "Sauvegarde de l'ancienne configuration..."
        cp "$CONFIG_FILE" "${CONFIG_FILE}.backup.$(date +%s)"
    fi
    
    create_default_config
}

# Afficher l'aide
show_help() {
    cat << 'EOF'
Usage: raid-monitor-config [OPTION]

Options:
  -c, --create      Créer la configuration par défaut
  -s, --show        Afficher la configuration actuelle
  -e, --edit        Éditer la configuration
  -v, --validate    Valider la configuration
  -r, --reset       Réinitialiser à la configuration par défaut
  -d, --delete      Supprimer la configuration
  -l, --locate      Afficher le chemin du fichier de configuration
  -h, --help        Afficher cette aide

Exemples:
  raid-monitor-config --create      # Créer la configuration
  raid-monitor-config --edit        # Éditer avec l'éditeur par défaut
  raid-monitor-config --validate    # Vérifier la configuration

Configuration localisée dans: ~/.config/raid-monitor/config.conf
EOF
}

# Afficher l'emplacement
show_location() {
    echo "$CONFIG_FILE"
}

# Supprimer la configuration
delete_config() {
    if [ -f "$CONFIG_FILE" ]; then
        read -p "Êtes-vous certain(e) de vouloir supprimer la configuration? (o/n) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Oo]$ ]]; then
            rm "$CONFIG_FILE"
            echo "✓ Configuration supprimée"
        else
            echo "Suppression annulée"
        fi
    else
        echo "✗ Aucune configuration à supprimer"
    fi
}

# Traitement des arguments
case "${1:-}" in
    -c|--create)
        create_default_config
        ;;
    -s|--show)
        show_config
        ;;
    -e|--edit)
        edit_config
        ;;
    -v|--validate)
        validate_config
        ;;
    -r|--reset)
        reset_config
        ;;
    -d|--delete)
        delete_config
        ;;
    -l|--locate)
        show_location
        ;;
    -h|--help|"")
        show_help
        ;;
    *)
        echo "Option inconnue: $1"
        show_help
        exit 1
        ;;
esac
