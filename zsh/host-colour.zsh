# sets DOTFILES_HOST_FG to palette 5 of this machine's dotfiles theme, as a
# hex prompt colour, so a shell on another machine shows that machine's theme
# in its hostname. ~/.zshrc sources this above instant prompt, which expands the
# prompt before dotfiles.zsh loads
() {
    local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles"
    local root="${DOTFILES_DIR:-$HOME/dotfiles}"
    [[ -r "$config_dir/current-theme" ]] || return

    local name="$(<"$config_dir/current-theme")"
    name="${name//[^a-zA-Z0-9._-]/}"
    local theme_file="$root/themes/$name.theme"
    [[ -r "$theme_file" ]] || theme_file="$root/themes/generated/$name.theme"
    [[ -n "$name" && -r "$theme_file" ]] || return

    local line=${(M)${(f)"$(<"$theme_file")"}:#GHOSTTY_PALETTE_5=*}
    [[ "$line" =~ '#[0-9a-fA-F]{6}' ]] || return
    typeset -g DOTFILES_HOST_FG="%F{$MATCH}"
}
