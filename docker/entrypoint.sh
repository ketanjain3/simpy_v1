#!/bin/bash
set -e

# Entrypoint script for Asterisk container
# Validates configuration and starts Asterisk with proper logging

echo "=========================================="
echo "Starting Asterisk PJSIP Learning Container"
echo "=========================================="

# Configuration file locations
PJSIP_CONF="/etc/asterisk/pjsip.conf"
EXTENSIONS_CONF="/etc/asterisk/extensions.conf"
MODULES_CONF="/etc/asterisk/modules.conf"

# Validate that required configuration files exist
echo "Validating configuration files..."

if [ ! -f "$PJSIP_CONF" ]; then
    echo "ERROR: $PJSIP_CONF not found!"
    echo "Please mount this configuration file as a volume."
    exit 1
fi

if [ ! -f "$EXTENSIONS_CONF" ]; then
    echo "ERROR: $EXTENSIONS_CONF not found!"
    echo "Please mount this configuration file as a volume."
    exit 1
fi

if [ ! -f "$MODULES_CONF" ]; then
    echo "WARNING: $MODULES_CONF not found. Using defaults."
fi

echo "Configuration files validated successfully."
echo ""

# Set verbosity level from environment variable (default: 3)
VERBOSITY=${ASTERISK_VERBOSITY:-3}
VERBOSE_FLAG=$(printf 'v%.0s' $(seq 1 $VERBOSITY))

echo "Starting Asterisk with verbosity level: $VERBOSITY"
echo "Command: /usr/sbin/asterisk -f -U asterisk -G asterisk -$VERBOSE_FLAG"
echo ""
echo "To access CLI: docker exec -it asterisk asterisk -rvvvvv"
echo "=========================================="
echo ""

# Start Asterisk in foreground mode
# -f: foreground mode (don't daemonize)
# -U: run as user
# -G: run as group
# -vvv: verbosity level (adjustable)
exec /usr/sbin/asterisk -f -U asterisk -G asterisk "-$VERBOSE_FLAG" "$@"
