#!/usr/bin/env bash

# Server profile (Linux homelab): headless CLI tools, MOTD, SSH hardening,
# Claude Code + Antigravity CLI (no desktop apps, no Codex config).

# shellcheck disable=SC2034
RUN_SUDO_DEFAULT=true
# shellcheck disable=SC2034
AI_ENABLE_CLAUDE=true
# shellcheck disable=SC2034
AI_ENABLE_ANTIGRAVITY=true
# shellcheck disable=SC2034
AI_ENABLE_CODEX=false

profile_extras() {
    echo "motd:Server welcome screen — custom message on SSH login (sudo)"
}
