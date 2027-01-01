# bash completion for night-janitor
# Install: source this file, or copy it to a bash-completion directory.
_night_janitor() {
    local cur prev
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"
    case "$prev" in
        --min-age)  COMPREPLY=($(compgen -W "30m 6h 24h 2d 7d" -- "$cur")); return ;;
        --min-size) COMPREPLY=($(compgen -W "500k 100M 1G" -- "$cur")); return ;;
        --config) COMPREPLY=($(compgen -f -- "$cur")); return ;;
        --exclude|--max-delete) return ;;
    esac
    if [[ "$cur" == -* ]]; then
        COMPREPLY=($(compgen -W "--apply --config --quiet -q --min-age --min-size --exclude --max-delete --verbose -v --json --version --help -h" -- "$cur"))
    else
        COMPREPLY=($(compgen -d -- "$cur"))
    fi
}
complete -F _night_janitor night-janitor
