# Serial consoles (ttyS*) do not tell Linux the size of the terminal window,
# so programs like htop assume 80x24. Ask the terminal for its size at login
# and set it. After resizing the PuTTY window, run "resize" again.
resize() {
    [ -t 0 ] || return 0
    local old rows cols
    old=$(stty -g)
    stty raw -echo min 0 time 5
    # save cursor, move to the far corner, ask where the cursor is, restore
    printf '\0337\033[r\033[999;999H\033[6n\0338' > /dev/tty
    IFS='[;R' read -r _ rows cols _ < /dev/tty
    stty "$old"
    if [ -n "$rows" ] && [ -n "$cols" ]; then
        stty rows "$rows" cols "$cols"
    fi
}
case "$(tty 2>/dev/null)" in
    /dev/ttyS*) resize ;;
esac
