# ──────────────────────────────────────────────────────────────
#  Couleurs supplémentaires — pilotées par ~/.config/color.sh
#  (couleur des dossiers dans les listings ls / eza)
# ──────────────────────────────────────────────────────────────

# Dossiers en gras + accent bleu (di = directory, 24 bits)
set -gx EZA_COLORS "di=1;38;2;118;146;172:*.md=38;2;238;234;226:*.markdown=38;2;238;234;226:*.json=38;2;238;234;226:*.js=38;2;238;234;226:*.mjs=38;2;238;234;226:*.cjs=38;2;238;234;226:*.ts=38;2;238;234;226:*.tsx=38;2;238;234;226:*.jsx=38;2;238;234;226:*.config.js=38;2;238;234;226:*.config.ts=38;2;238;234;226:*.yml=38;2;238;234;226:*.yaml=38;2;238;234;226:Dockerfile=38;2;238;234;226:Dockerfile.*=38;2;238;234;226:Makefile=38;2;238;234;226"
set -gx LS_COLORS "di=1;38;2;118;146;172:*.md=38;2;238;234;226:*.markdown=38;2;238;234;226:*.json=38;2;238;234;226:*.js=38;2;238;234;226:*.mjs=38;2;238;234;226:*.cjs=38;2;238;234;226:*.ts=38;2;238;234;226:*.tsx=38;2;238;234;226:*.jsx=38;2;238;234;226:*.config.js=38;2;238;234;226:*.config.ts=38;2;238;234;226:*.yml=38;2;238;234;226:*.yaml=38;2;238;234;226:Dockerfile=38;2;238;234;226:Dockerfile.*=38;2;238;234;226:Makefile=38;2;238;234;226"

if status is-interactive
    # eza (installé) avec dossiers regroupés en tête
    alias ls 'eza --group-directories-first'
    alias ll 'eza -l --group-directories-first'
    alias la 'eza -la --group-directories-first'
end

# Prompt final compact + couleurs de l'historique
set -g fish_transient_prompt 1
