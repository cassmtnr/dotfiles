# shellcheck shell=bash
# ui.sh — terminal UI for setup scripts: prompts, menus, and a step runner.
# Self-contained, pure bash 3.2. Full documentation: UI.md

# `return` fails outside a sourced file
if ! (return 0 2> /dev/null); then
    printf 'ui.sh is a library: source it, do not run it.\n' >&2
    exit 1
fi

# Re-sourcing must not wipe recorded steps
[[ -n "${UI_VERSION:-}" ]] && return 0
UI_VERSION="1.0.0"

# Configuration: overridable before or after sourcing

: "${UI_INDENT:=  }"        # leading whitespace on status lines
: "${UI_TAIL_LINES:=15}"    # lines of a failed step's output to show inline
: "${UI_SPINNER_INTERVAL:=0.1}"

# Read at call time: callers often set it after sourcing. VERBOSE is a fallback.
_ui_verbose() { [[ "${UI_VERBOSE:-${VERBOSE:-false}}" == "true" ]]; }

# Palette: one table, so a colour is one line. No colour under NO_COLOR or
# when stderr is not a terminal.

# Assign only if the caller has not already set it
_ui_default() { [[ -n "${!1+set}" ]] || printf -v "$1" '%s' "$2"; }

_ui_init_palette() {
    local colour=1 entry name sgr
    [[ -n "${NO_COLOR:-}" || ! -t 2 ]] && colour=0
    for entry in \
        "BLACK:0;30"   "RED:0;31"     "GREEN:0;32"   "YELLOW:1;33" \
        "BLUE:0;34"    "MAGENTA:0;35" "CYAN:0;36"    "WHITE:0;37"  \
        "BOLD:1"       "DIM:2"        "UNDERLINE:4"  "REVERSE:7"   \
        "NC:0"
    do
        name="UI_${entry%%:*}"
        sgr="${entry#*:}"
        if [[ $colour -eq 1 ]]; then printf -v sgr '\033[%sm' "$sgr"; else sgr=""; fi
        _ui_default "$name" "$sgr"
    done
}
_ui_init_palette

# Glyphs fall back to ASCII outside a UTF-8 locale
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *[Uu][Tt][Ff]*)
        : "${UI_GLYPH_OK:=✓}" "${UI_GLYPH_FAIL:=✗}" "${UI_GLYPH_SKIP:=−}"
        : "${UI_GLYPH_RULE:=─}" "${UI_GLYPH_BULLET:=·}"
        : "${UI_CAP_L:=╶}" "${UI_CAP_R:=╴}"
        _UI_FRAMES=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏) ;;
    *)
        : "${UI_GLYPH_OK:=+}" "${UI_GLYPH_FAIL:=x}" "${UI_GLYPH_SKIP:=-}"
        : "${UI_GLYPH_RULE:=-}" "${UI_GLYPH_BULLET:=:}"
        : "${UI_CAP_L:=}" "${UI_CAP_R:=}"
        # SC1003: the backslash is a spinner frame, not an escape
        # shellcheck disable=SC1003
        _UI_FRAMES=('|' '/' '-' '\') ;;
esac

# State. UI_SKIPPED and _UI_WARNINGS carry results out of a captured step.
_UI_STEP_NAMES=()
_UI_STEP_STATUS=()
UI_SKIPPED=""
_UI_WARNINGS=()

# Private, so a host project's warning() stays untouched. %s, not %b.
_ui_warn() { printf '%s[WARNING]%s %s\n' "$UI_YELLOW" "$UI_NC" "$1" >&2; }

# Terminal width, or 80. `|| cols=80` keeps pipefail + errexit from killing the caller.
_ui_term_cols() {
    local cols
    cols=$(stty size < /dev/tty 2> /dev/null | cut -d' ' -f2) || cols=80
    case "$cols" in (*[!0-9]*|'') cols=80 ;; esac
    # a pty can report 0 columns
    [[ $cols -lt 40 ]] && cols=80
    printf '%s\n' "$cols"
}

# _ui_line colours the glyph only; _ui_line_dim dims the whole row
_ui_line()     { printf '%s%s%s%s %s\n' "$UI_INDENT" "$2" "$1" "$UI_NC" "$3" >&2; }
_ui_line_dim() { printf '%s%s%s %s%s\n' "$UI_INDENT" "$UI_DIM" "$1" "$2" "$UI_NC" >&2; }

# Fences off a failed step's output
_ui_rule() {
    local label="$1" bar="" i
    if [[ -n "$label" ]]; then
        printf '    %s%s%s %s %s%s%s\n' "$UI_DIM" "$UI_CAP_L" "$UI_GLYPH_RULE" \
            "$label" "$UI_GLYPH_RULE" "$UI_CAP_R" "$UI_NC" >&2
    else
        for ((i = 0; i < 17; i++)); do bar="$bar$UI_GLYPH_RULE"; done
        printf '    %s%s%s%s%s\n' "$UI_DIM" "$UI_CAP_L" "$bar" "$UI_CAP_R" "$UI_NC" >&2
    fi
}

ui_header() { printf '\n%s%s%s\n' "$UI_BOLD" "$1" "$UI_NC" >&2; }

ui_ok()   { _ui_line "$UI_GLYPH_OK"   "$UI_GREEN" "$1"; }
ui_fail() { _ui_line "$UI_GLYPH_FAIL" "$UI_RED"   "$1"; }

# Records the reason for ui_run_step, which captures the step's output
ui_skip() { UI_SKIPPED="$1"; _ui_line_dim "$UI_GLYPH_SKIP" "$1"; }

# Recorded warnings are replayed after the step's status line; plain output
# from a successful step is discarded
ui_warn() { _UI_WARNINGS+=("$1"); _ui_warn "$1"; }

# ui_confirm "Question?" [y|n] -> 0 yes / 1 no. The default also answers non-TTY runs.
ui_confirm() {
    local q="$1" def="${2:-n}" answer hint
    if [[ ! -t 0 ]]; then [[ "$def" == "y" ]]; return; fi
    if [[ "$def" == "y" ]]; then hint="Y/n"; else hint="y/N"; fi
    printf '%s[?]%s %s [%s] ' "$UI_BLUE" "$UI_NC" "$q" "$hint" >&2
    read -r answer || answer=""
    case "$answer" in
        [Yy]*) return 0 ;;
        [Nn]*) return 1 ;;
        *)     [[ "$def" == "y" ]] ;;
    esac
}

# ui_choose "prompt" "value:label"... -> prints one value (the first on non-TTY).
# Cancel prints nothing and returns 1, so a retry loop stays interruptible.
ui_choose() {
    local prompt="$1"; shift
    [[ $# -gt 0 ]] || { _ui_warn "ui_choose: no options given"; return 2; }
    local options=("$@") i answer
    if [[ ! -t 0 ]]; then printf '%s\n' "${options[0]%%:*}"; return 0; fi
    printf '%s\n' "$prompt" >&2
    for ((i = 0; i < $#; i++)); do
        printf '  %d) %s\n' "$((i + 1))" "${options[$i]#*:}" >&2
    done
    printf '%s[?]%s choice [1] ' "$UI_BLUE" "$UI_NC" >&2
    read -r answer || { printf '\n' >&2; return 1; }
    case "$answer" in (*[!0-9]*|'') answer=1 ;; esac
    # 10#: "08"/"09" are invalid octal and would make the bounds test error out
    answer=$((10#$answer))
    [[ $answer -ge 1 && $answer -le $# ]] || answer=1
    printf '%s\n' "${options[$((answer - 1))]%%:*}"
}

# ui_choose_many "prompt" "value:label"... -> selected values, one per line.
# Selects nothing on cancel or without a TTY.
ui_choose_many() {
    [[ -t 0 ]] || return 0
    _ui_choose_many "$@"
}

_ui_replay_warnings() {
    local w
    [[ ${#_UI_WARNINGS[@]} -gt 0 ]] || return 0
    for w in "${_UI_WARNINGS[@]}"; do _ui_warn "$w"; done
    _UI_WARNINGS=()
}

_ui_record() { _UI_STEP_NAMES+=("$1"); _UI_STEP_STATUS+=("$2"); }

# Background spinner showing the capture file's last line. The step stays in
# the current shell so its exports survive. It hides sudo prompts: callers
# must authenticate before a step, never inside one.
_ui_spinner() {
    local label="$1" out="$2" parent="$3"
    local n=${#_UI_FRAMES[@]} i=0 last="" cols avail
    SECONDS=0   # wall clock: frame counts undercount
    cols=$(_ui_term_cols)
    avail=$((cols - ${#label} - 22))   # room after "  x <label> (999s) . "
    [[ $avail -lt 12 ]] && avail=12
    # Watch the parent, not a trap: async children ignore SIGINT in scripts
    while kill -0 "$parent" 2> /dev/null; do
        # poll the capture file twice a second rather than every frame
        if [[ $((i % 5)) -eq 0 ]]; then
            last="$(tail -n 1 "$out" 2> /dev/null | tr -d '\r\t' | cut -c "1-$avail")"
        fi
        printf '\r\033[K%s%s%s %s' "$UI_INDENT" "$UI_DIM" "${_UI_FRAMES[i % n]}" "$label" >&2
        [[ $SECONDS -ge 3 ]] && printf ' (%ds)' "$SECONDS" >&2
        [[ -n "$last" ]] && printf ' %s %s' "$UI_GLYPH_BULLET" "$last" >&2
        printf '%s' "$UI_NC" >&2
        i=$((i + 1))
        sleep "$UI_SPINNER_INTERVAL"
    done
}

# ui_run_step "Label" fn [args...]: captured output, spinner, one status line,
# retry/skip/abort on failure. A missing prerequisite is ui_skip + return 0;
# nonzero is a real failure.
ui_run_step() {
    local label="$1" out rc action spin_pid; shift
    # Explicit template: `mktemp -t` differs between BSD and GNU
    out="$(mktemp "${TMPDIR:-/tmp}/ui-step.XXXXXX")" || { _ui_warn "mktemp failed"; return 1; }
    while true; do
        rc=0
        spin_pid=""
        UI_SKIPPED=""
        _UI_WARNINGS=()
        : > "$out"   # fresh capture per attempt, so a retry's tail is its own
        if ! _ui_verbose && [[ -t 2 ]]; then
            _ui_spinner "$label" "$out" "$$" &
            spin_pid=$!
        fi
        if _ui_verbose; then
            # >(tee), not a pipe: a pipe would run the step in a subshell and
            # return tee's exit code
            "$@" > >(tee "$out" >&2) 2>&1 || rc=$?
        else
            "$@" > "$out" 2>&1 || rc=$?
        fi
        if [[ -n "$spin_pid" ]]; then
            kill "$spin_pid" 2> /dev/null || true
            wait "$spin_pid" 2> /dev/null || true
            printf '\r\033[K' >&2
        fi

        if [[ $rc -eq 0 ]]; then
            if [[ -n "$UI_SKIPPED" ]]; then
                _ui_line_dim "$UI_GLYPH_SKIP" "$label ($UI_SKIPPED)"
                _ui_record "$label" skipped
            else
                ui_ok "$label"
                _ui_record "$label" ok
            fi
            _ui_replay_warnings
            rm -f "$out"
            return 0
        fi

        ui_fail "$label (exit $rc)"
        # No replay: the excerpt below already shows the warnings
        _UI_WARNINGS=()
        if _ui_verbose; then
            rm -f "$out"   # already streamed
        else
            _ui_rule "last $UI_TAIL_LINES lines"
            tail -n "$UI_TAIL_LINES" "$out" | sed 's/^/    /' >&2 || true
            _ui_rule ""
            _ui_warn "full output kept at: $out"
        fi

        if [[ ! -t 0 ]]; then
            _ui_record "$label" failed
            return 0   # non-interactive: record and move on
        fi
        action="$(ui_choose "\"$label\" failed — what now?" \
            "retry:Try again (fix the problem in another terminal first if needed)" \
            "skip:Skip this step and continue" \
            "abort:Stop here")" || action="abort"
        case "$action" in
            retry) continue ;;
            abort) _ui_record "$label" aborted; ui_summary; exit 1 ;;
            *)     _ui_record "$label" skipped; return 0 ;;
        esac
    done
}

# Alias; delete this line if the host project defines its own run_step
run_step() { ui_run_step "$@"; }

# Returns 1 if anything failed or aborted; prints nothing when no steps ran
ui_summary() {
    local i bad=0
    [[ ${#_UI_STEP_NAMES[@]} -gt 0 ]] || return 0
    ui_header "Summary"
    for ((i = 0; i < ${#_UI_STEP_NAMES[@]}; i++)); do
        case "${_UI_STEP_STATUS[$i]}" in
            ok)      ui_ok "${_UI_STEP_NAMES[$i]}" ;;
            # _ui_line_dim, not ui_skip: the summary must not clobber UI_SKIPPED
            skipped) _ui_line_dim "$UI_GLYPH_SKIP" "${_UI_STEP_NAMES[$i]} (skipped)" ;;
            *)       ui_fail "${_UI_STEP_NAMES[$i]} (${_UI_STEP_STATUS[$i]})"; bad=1 ;;
        esac
    done
    return $bad
}

# Discard recorded steps, e.g. for a summary per phase
ui_reset() { _UI_STEP_NAMES=(); _UI_STEP_STATUS=(); UI_SKIPPED=""; }

# Restore the terminal. Reads _ui_saved_stty from _ui_choose_many via dynamic scope.
_ui_choose_restore() {
    if [[ -n "${_ui_saved_stty:-}" ]]; then
        stty "$_ui_saved_stty" < /dev/tty 2> /dev/null || true
    fi
    printf '\033[?25h' > /dev/tty 2> /dev/null || true   # show cursor
}

# Arrow-key checkbox menu drawn on /dev/tty; prints selected values. The
# caller must ensure a TTY. bash 3.2: no namerefs, no fractional `read -t`.
_ui_choose_many() {
    local prompt="$1"; shift
    local options=("$@") n=$# selected=() i cursor=0 first=1 cancelled=0

    [[ $n -gt 0 ]] || return 0
    for ((i = 0; i < n; i++)); do selected[i]=0; done

    # One row per label: the redraw moves the cursor up n rows
    local cols maxw
    cols=$(_ui_term_cols)
    maxw=$((cols - 8))
    [[ $maxw -lt 10 ]] && maxw=10

    # Save the caller's traps: the `trap -` below clears them
    local _ui_saved_stty _ui_prev_traps
    _ui_prev_traps="$(trap -p INT TERM EXIT)"
    _ui_saved_stty=$(stty -g < /dev/tty)
    trap '_ui_choose_restore; exit 130' INT TERM
    trap '_ui_choose_restore' EXIT
    stty -echo < /dev/tty
    printf '\033[?25l' > /dev/tty   # hide cursor

    printf '%s  %s(up/down move %s space toggle %s a all %s enter confirm %s q cancel)%s\n' \
        "$prompt" "$UI_DIM" "$UI_GLYPH_BULLET" "$UI_GLYPH_BULLET" \
        "$UI_GLYPH_BULLET" "$UI_GLYPH_BULLET" "$UI_NC" > /dev/tty

    local key rest label box
    while true; do
        if [[ $first -eq 1 ]]; then first=0; else printf '\033[%dA' "$n" > /dev/tty; fi
        for ((i = 0; i < n; i++)); do
            label="${options[$i]#*:}"
            label="${label:0:$maxw}"
            if [[ ${selected[$i]} -eq 1 ]]; then box='x'; else box=' '; fi
            if [[ $i -eq $cursor ]]; then
                printf '\r\033[K%s > [%s] %s %s\n' "$UI_REVERSE" "$box" "$label" "$UI_NC" > /dev/tty
            else
                printf '\r\033[K   [%s] %s\n' "$box" "$label" > /dev/tty
            fi
        done

        IFS= read -rsn1 key < /dev/tty || { cancelled=1; break; }
        case "$key" in
            ''|$'\n'|$'\r') break ;;                       # Enter confirms
            $'\x1b')                                       # arrow keys or bare Esc
                # Arrows send 2 more bytes at once; a bare Esc times out
                read -rsn2 -t 1 rest < /dev/tty 2> /dev/null || rest=''
                case "$rest" in
                    '[A'|'OA') cursor=$(( (cursor - 1 + n) % n )) ;;   # up
                    '[B'|'OB') cursor=$(( (cursor + 1) % n )) ;;       # down
                    '')        cancelled=1; break ;;                   # bare Esc
                esac ;;
            k|K) cursor=$(( (cursor - 1 + n) % n )) ;;
            j|J) cursor=$(( (cursor + 1) % n )) ;;
            ' ') selected[cursor]=$(( 1 - ${selected[$cursor]} )) ;;
            a|A)                                           # toggle all on/off
                local all=1
                for ((i = 0; i < n; i++)); do
                    [[ ${selected[$i]} -eq 0 ]] && all=0
                done
                for ((i = 0; i < n; i++)); do selected[i]=$(( 1 - all )); done ;;
            q|Q) cancelled=1; break ;;
        esac
    done

    _ui_choose_restore
    trap - INT TERM EXIT
    eval "${_ui_prev_traps:-}"

    [[ $cancelled -eq 1 ]] && return 0
    for ((i = 0; i < n; i++)); do
        [[ ${selected[$i]} -eq 1 ]] && printf '%s\n' "${options[$i]%%:*}"
    done
    return 0
}
