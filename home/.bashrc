# Omarchy environment (OMARCHY_PATH + PATH), needed even for non-interactive shells
[[ -r /usr/share/omarchy/default/bash/env-bootstrap ]] && source /usr/share/omarchy/default/bash/env-bootstrap

# If not running interactively, don't do anything else (leave this above the rc source)
if [[ $- != *i* ]]; then
    # Vendor-installed CLI launchers take precedence over mise shims over SSH.
    export PATH="$HOME/.local/bin:$PATH"
    return
fi

# All the default Omarchy aliases and functions
# (don't mess with these directly, just overwrite them here!)
source "$OMARCHY_PATH/default/bash/rc"

# Add your own exports, aliases, and functions here.
#
# Make an alias for invoking commands you use constantly
# alias p='python'

# Personal commands and prompt shared with the other Omarchy workstation.
if [[ $- == *i* && -r "$HOME/.config/bash/portable-settings.sh" ]]; then
    . "$HOME/.config/bash/portable-settings.sh"
fi


# Added by Antigravity CLI installer
export PATH="/home/dj/.local/bin:$PATH"
