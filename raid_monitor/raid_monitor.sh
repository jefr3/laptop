#!/bin/bash

################################################################################
# Script de Monitoring du Rebuild RAID sur Ubuntu
# Affiche l'état du RAID, les statistiques disques et les erreurs kernel
################################################################################

set -o pipefail

# Couleurs
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Fonction pour afficher les en-têtes
print_header() {
    echo -e "${BLUE}╔════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║${NC} $1"
    echo -e "${BLUE}╚════════════════════════════════════════════════════════╝${NC}"
}

# Fonction pour afficher une ligne
print_line() {
    echo -e "${CYAN}───────────────────────────────────────────────────────${NC}"
}

# Afficher l'état du RAID
show_raid_status() {
    print_header "État du RAID"
    
    if [ ! -f /proc/mdstat ]; then
        echo -e "${RED}✗ Aucun RAID détecté${NC}"
        return 1
    fi
    
    cat /proc/mdstat | head -20
    
    # Détails supplémentaires
    print_line
    echo -e "${CYAN}Périphériques RAID détectés:${NC}"
    ls -1 /dev/md* 2>/dev/null | grep -v p || echo "Aucun périphérique md"
}

# Afficher le statut détaillé avec mdadm
show_mdadm_status() {
    if ! command -v mdadm &> /dev/null; then
        echo -e "${YELLOW}⚠ mdadm non installé${NC}"
        return
    fi
    
    print_line
    echo -e "${CYAN}Détails mdadm:${NC}"
    
    for raid in /dev/md*; do
        if [ -b "$raid" ] && [ "$raid" != "/dev/md" ]; then
            echo ""
            echo -e "${GREEN}$raid:${NC}"
            mdadm --detail "$raid" 2>/dev/null | grep -E "Version|Raid Level|Array UUID|Total Devices|State|Consistency|Rebuild Status|Check Status" || echo "  Impossible de récupérer les détails"
        fi
    done
}

# Afficher les statistiques d'utilisation des disques
show_disk_usage() {
    print_header "Utilisation des Disques"
    
    echo -e "${CYAN}Espace utilisé (df):${NC}"
    df -h | awk 'NR==1 {printf "%-20s %10s %10s %10s %5s %s\n", $1, $2, $3, $4, $5, $6} 
                 NR>1 {
                     usage = $(NF-1);
                     gsub(/%/, "", usage);
                     if (usage >= 90) 
                         printf "${RED}%-20s${NC} %10s %10s %10s ${RED}%5s${NC} %s\n", $1, $2, $3, $4, $5, $6;
                     else if (usage >= 75)
                         printf "%-20s %10s %10s %10s ${YELLOW}%5s${NC} %s\n", $1, $2, $3, $4, $5, $6;
                     else
                         printf "%-20s %10s %10s %10s ${GREEN}%5s${NC} %s\n", $1, $2, $3, $4, $5, $6;
                 }'
    
    print_line
    echo -e "${CYAN}Disques physiques (lsblk):${NC}"
    lsblk -d -o NAME,SIZE,TYPE,RO 2>/dev/null | head -10
}

# Afficher les I/O stats
show_io_stats() {
    print_line
    echo -e "${CYAN}Statistiques I/O du système (iostat):${NC}"
    
    if ! command -v iostat &> /dev/null; then
        echo -e "${YELLOW}⚠ iostat non disponible (installer sysstat: sudo apt install sysstat)${NC}"
        return
    fi
    
    iostat -x 1 2 2>/dev/null | tail -20
}

# Afficher les erreurs kernel
show_kernel_errors() {
    print_header "Erreurs Kernel"
    
    # Dernières erreurs journalctl
    echo -e "${CYAN}Erreurs récentes (journalctl - dernièes 30 min):${NC}"
    journalctl --since "30 minutes ago" -p err -q 2>/dev/null | tail -10 || \
    dmesg | tail -15 | grep -i "error\|fail\|warning"
    
    print_line
    echo -e "${CYAN}Erreurs RAID/MD spécifiquement:${NC}"
    journalctl --since "30 minutes ago" -q 2>/dev/null | grep -i "md\|raid" | tail -10 || \
    dmesg | grep -i "md\|raid" | tail -10 || \
    echo "Aucune erreur RAID détectée"
    
    print_line
    echo -e "${CYAN}Avertissements du kernel:${NC}"
    dmesg | grep -i "warn" | tail -5 || echo "Aucun avertissement"
}

# Afficher les performances RAID pendant le rebuild
show_rebuild_performance() {
    print_header "Performance du Rebuild"
    
    # Estimation du temps restant
    if [ -f /proc/mdstat ]; then
        echo -e "${CYAN}Informations du rebuild RAID:${NC}"
        grep -E "recovery|resync|check" /proc/mdstat || echo "Aucun rebuild en cours"
        
        print_line
        echo -e "${CYAN}Estimations de temps restant depuis dmesg:${NC}"
        dmesg | grep -i "recovery" | tail -3 || echo "Informations non disponibles"
    fi
}

# Afficher les problèmes potentiels
show_issues_check() {
    print_header "Vérification des Problèmes"
    
    local issues_found=0
    
    # Vérifier les disques défaillants
    if [ -f /proc/mdstat ]; then
        if grep -q "\[_\|<\|>\|U\+_" /proc/mdstat; then
            echo -e "${RED}✗ Au moins un disque semble défaillant!${NC}"
            issues_found=1
        else
            echo -e "${GREEN}✓ Tous les disques semblent fonctionnels${NC}"
        fi
    fi
    
    # Vérifier l'espace disque
    usage=$(df / | awk 'NR==2 {gsub(/%/, "", $5); print $5}')
    if [ "$usage" -gt 90 ]; then
        echo -e "${RED}✗ Espace disque critique (${usage}%)${NC}"
        issues_found=1
    elif [ "$usage" -gt 75 ]; then
        echo -e "${YELLOW}⚠ Espace disque élevé (${usage}%)${NC}"
    else
        echo -e "${GREEN}✓ Espace disque OK (${usage}%)${NC}"
    fi
    
    # Vérifier les erreurs I/O
    if dmesg | tail -100 | grep -qi "i/o error\|ata.*error"; then
        echo -e "${RED}✗ Erreurs I/O détectées récemment${NC}"
        issues_found=1
    else
        echo -e "${GREEN}✓ Pas d'erreurs I/O récentes${NC}"
    fi
    
    # Vérifier la température
    if command -v sensors &> /dev/null; then
        high_temp=$(sensors 2>/dev/null | grep -i "high\|crit" | head -1)
        if [ -n "$high_temp" ]; then
            echo -e "${YELLOW}⚠ Température élevée: $high_temp${NC}"
        else
            echo -e "${GREEN}✓ Températures normales${NC}"
        fi
    fi
    
    return $issues_found
}

# Afficher les informations système
show_system_info() {
    print_header "Informations Système"
    
    echo -e "${CYAN}Date/Heure:${NC} $(date '+%Y-%m-%d %H:%M:%S')"
    echo -e "${CYAN}Uptime:${NC} $(uptime -p 2>/dev/null || uptime)"
    echo -e "${CYAN}CPU:${NC} $(grep -c "^processor" /proc/cpuinfo) cores"
    echo -e "${CYAN}RAM:${NC} $(free -h | awk 'NR==2 {print $2}' 2>/dev/null || echo 'N/A')"
    echo -e "${CYAN}Charge moyenne:${NC} $(cat /proc/loadavg | awk '{print $1, $2, $3}')"
}

# Fonction principale
main() {
    clear
    
    # Vérifier les permissions
    if [ ! -r /proc/mdstat ] && [ "$EUID" -ne 0 ]; then
        echo -e "${RED}Certaines informations nécessitent des permissions root.${NC}"
        echo "Exécutez avec: sudo $0"
        echo ""
    fi
    
    # Afficher toutes les sections
    show_system_info
    echo ""
    
    show_raid_status
    show_mdadm_status
    echo ""
    
    show_disk_usage
    show_io_stats
    echo ""
    
    show_rebuild_performance
    echo ""
    
    show_kernel_errors
    echo ""
    
    show_issues_check
    echo ""
}

# Affichage continu avec mise à jour
if [ "$1" == "-w" ] || [ "$1" == "--watch" ]; then
    interval=${2:-5}
    echo "Mode continu - Mise à jour toutes les ${interval}s (Ctrl+C pour quitter)"
    sleep 2
    while true; do
        clear
        main
        echo ""
        echo -e "${YELLOW}Mise à jour dans ${interval}s (Ctrl+C pour arrêter)${NC}"
        sleep "$interval"
    done
else
    main
fi
