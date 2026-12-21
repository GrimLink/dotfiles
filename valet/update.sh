#!/bin/bash

set -o pipefail

RESET='\033[0m'
GREEN='\033[1;32m'
RED='\033[0;31m'

CA_PEM="$HOME/.config/valet/CA/LaravelValetCASelfSigned.pem"
TRUST_RIGHT="com.apple.trust-settings.admin"

function StepSection() {
  echo -e "${GREEN}$*${RESET}"
}

function CaTrusted() {
  [[ -f "$CA_PEM" ]] && security verify-cert -c "$CA_PEM" &> /dev/null
}

if ! command -v valet &> /dev/null; then
  echo -e "${RED}Valet is not installed, run './valet/install.sh' first${RESET}"
  exit 1
fi

FORCE=false
[[ "$1" == "--force" ]] && FORCE=true

OLD_VERSION=$(valet --version)

StepSection "Updating Valet ($OLD_VERSION)"
if ! composer global update laravel/valet; then
  echo -e "${RED}Composer could not update Valet, nothing else was changed${RESET}"
  exit 1
fi

NEW_VERSION=$(valet --version)
if [[ "$OLD_VERSION" == "$NEW_VERSION" && "$FORCE" == false ]]; then
  echo "Already on $NEW_VERSION, nothing to install. Use '--force' to run 'valet install' anyway."
  exit 0
fi

# 'valet install' renews every secured site, and trusts the CA again when macOS
# no longer does. Trusting needs a password dialog that cannot show over SSH or
# from a script, so Valet gives up halfway with nginx stopped and HTTPS gone.
# Allowing trust changes for the length of the install avoids the dialog.
if ! CaTrusted; then
  StepSection "The Valet CA is not trusted, allowing trust changes during the install"
  TRUST_BACKUP=$(mktemp)
  security authorizationdb read "$TRUST_RIGHT" > "$TRUST_BACKUP" 2>/dev/null

  if ! grep -q "<key>rule</key>" "$TRUST_BACKUP"; then
    echo -e "${RED}Could not read the current '$TRUST_RIGHT' rule, so it could not be restored${RESET}"
    echo "Run 'valet install' from a Terminal on this Mac instead, and confirm the password dialog."
    rm -f "$TRUST_BACKUP"
    exit 1
  fi

  # Left on 'allow', any process with sudo could change the trusted certificates
  trap 'sudo security authorizationdb write "$TRUST_RIGHT" < "$TRUST_BACKUP" && rm -f "$TRUST_BACKUP" && echo "Restored the $TRUST_RIGHT rule"' EXIT
  sudo security authorizationdb write "$TRUST_RIGHT" allow || exit 1
fi

StepSection "Running valet install ($NEW_VERSION)"
valet install
INSTALL_STATUS=$?

StepSection "Checking the result"
FAILED=false

if CaTrusted; then
  echo "✅ Valet CA trusted"
else
  echo -e "${RED}The Valet CA is not trusted${RESET}"
  FAILED=true
fi

if valet status &> /dev/null; then
  echo "✅ Valet services running"
else
  echo -e "${RED}Not every Valet service is running, see 'valet status'${RESET}"
  FAILED=true
fi

if [[ $INSTALL_STATUS -ne 0 || "$FAILED" == true ]]; then
  echo -e "${RED}The update did not finish cleanly.${RESET} Run this script again with '--force'."
  exit 1
fi

echo "Valet is updated from $OLD_VERSION to $NEW_VERSION"
