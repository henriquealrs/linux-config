export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME="agnoster"
plugins=(
  git
  bundler
  dotenv
  macos
  rake
  rbenv
)

# --- Shared history file (all sessions write here) ---
HISTFILE=~/.zsh_history
HISTSIZE=100000       # in-memory history size
SAVEHIST=100000       # lines saved to HISTFILE

# Write to shared file immediately, but DON'T import other sessions' history
# into the current session's local list automatically
setopt APPEND_HISTORY        # append (don't overwrite) on shell exit
setopt INC_APPEND_HISTORY    # write each command immediately as it runs
unsetopt SHARE_HISTORY       # don't auto-import other sessions' new commands

# --- Up/Down arrow: navigate only THIS session's history ---
up-line-or-local-history() {
    zle set-local-history 1
    zle up-line-or-history
    zle set-local-history 0
}
down-line-or-local-history() {
    zle set-local-history 1
    zle down-line-or-history
    zle set-local-history 0
}
zle -N up-line-or-local-history
zle -N down-line-or-local-history

bindkey '^[[A' up-line-or-local-history    # Up arrow
bindkey '^[[B' down-line-or-local-history  # Down arrow

# --- Ctrl+R: search across ALL sessions (reads full HISTFILE) ---
# The default fzf-history-widget or history-incremental-search-backward
# both read from HISTFILE, so no extra config needed.
# If you use the built-in Ctrl+R, force it to read the full file first:
bindkey '^R' history-incremental-pattern-search-backward

if [[ -f "$ZSH/oh-my-zsh.sh" ]]; then
  source "$ZSH/oh-my-zsh.sh"
fi

# Keep agnoster's styling but hide the user@host context segment.
prompt_context() {}
