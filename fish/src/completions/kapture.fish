# Print an optspec for argparse to handle cmd's options that are independent of any subcommand.
function __fish_kapture_global_optspecs
    string join \n h/help V/version
end

function __fish_kapture_needs_command
    # Figure out if the current invocation already has a command.
    set -l cmd (commandline -opc)
    set -e cmd[1]
    argparse -s (__fish_kapture_global_optspecs) -- $cmd 2>/dev/null
    or return
    if set -q argv[1]
        # Also print the command, so this can be used to figure out what it is.
        echo $argv[1]
        return 1
    end
    return 0
end

function __fish_kapture_using_subcommand
    set -l cmd (__fish_kapture_needs_command)
    test -z "$cmd"
    and return 1
    contains -- $cmd[1] $argv
end

complete -c kapture -n "__fish_kapture_needs_command" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_needs_command" -s V -l version -d 'Print version'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "doctor" -d 'Check Plasma version and required commands'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "save" -d 'Save the current setup as a named snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "list" -d 'List snapshots'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "show" -d 'Show snapshot details'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "remove" -d 'Remove a snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "update" -d 'Update a snapshot with the current setup (keeps name and creation date)'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "apply" -d 'Apply a snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "pin" -d 'Pin a snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "unpin" -d 'Unpin a snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "rename" -d 'Rename a snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "copy" -d 'Copy a snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "status" -d 'Show last applied snapshot and whether setup changed since'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "diff" -d 'Show differences from current setup or another snapshot'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "check" -d 'Check snapshot resources/values without applying'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "reset" -d 'Reset to KDE defaults for all categories'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "upgrade" -d 'Update kapture itself to the latest release'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "show-loader" -d 'Show the apply overlay for a duration (debug)'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "completions" -d 'Generate shell completion script'
complete -c kapture -n "__fish_kapture_needs_command" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c kapture -n "__fish_kapture_using_subcommand doctor" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand save" -s d -l description -d 'Description' -r
complete -c kapture -n "__fish_kapture_using_subcommand save" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand list" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand show" -l json -d 'Print raw JSON'
complete -c kapture -n "__fish_kapture_using_subcommand show" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand remove" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand update" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand apply" -l skip -d 'Skip categories by id (repeatable, comma-separated)' -r
complete -c kapture -n "__fish_kapture_using_subcommand apply" -l theme -d 'Overlay theme: dark or light' -r
complete -c kapture -n "__fish_kapture_using_subcommand apply" -l dry-run -d 'Print planned changes only'
complete -c kapture -n "__fish_kapture_using_subcommand apply" -l no-overlay -d 'Skip the GUI overlay/loader'
complete -c kapture -n "__fish_kapture_using_subcommand apply" -s y -l yes -d 'Skip interactive prompts and proceed'
complete -c kapture -n "__fish_kapture_using_subcommand apply" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand pin" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand unpin" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand rename" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand copy" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand status" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand diff" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand check" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand reset" -l theme -d 'Overlay theme: dark or light' -r
complete -c kapture -n "__fish_kapture_using_subcommand reset" -l no-overlay -d 'Skip the GUI overlay/loader'
complete -c kapture -n "__fish_kapture_using_subcommand reset" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand upgrade" -l check -d 'Only check whether a newer version exists'
complete -c kapture -n "__fish_kapture_using_subcommand upgrade" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand show-loader" -l duration -d 'Duration in seconds (max 10)' -r
complete -c kapture -n "__fish_kapture_using_subcommand show-loader" -l fade-in-ms -d 'Fade-in duration in milliseconds (overrides config fadeInMs)' -r
complete -c kapture -n "__fish_kapture_using_subcommand show-loader" -l fade-out-ms -d 'Fade-out duration in milliseconds (overrides config fadeOutMs)' -r
complete -c kapture -n "__fish_kapture_using_subcommand show-loader" -l theme -d 'Overlay theme: dark or light' -r
complete -c kapture -n "__fish_kapture_using_subcommand show-loader" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand completions" -s h -l help -d 'Print help'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "doctor" -d 'Check Plasma version and required commands'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "save" -d 'Save the current setup as a named snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "list" -d 'List snapshots'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "show" -d 'Show snapshot details'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "remove" -d 'Remove a snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "update" -d 'Update a snapshot with the current setup (keeps name and creation date)'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "apply" -d 'Apply a snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "pin" -d 'Pin a snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "unpin" -d 'Unpin a snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "rename" -d 'Rename a snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "copy" -d 'Copy a snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "status" -d 'Show last applied snapshot and whether setup changed since'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "diff" -d 'Show differences from current setup or another snapshot'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "check" -d 'Check snapshot resources/values without applying'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "reset" -d 'Reset to KDE defaults for all categories'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "upgrade" -d 'Update kapture itself to the latest release'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "show-loader" -d 'Show the apply overlay for a duration (debug)'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "completions" -d 'Generate shell completion script'
complete -c kapture -n "__fish_kapture_using_subcommand help; and not __fish_seen_subcommand_from doctor save list show remove update apply pin unpin rename copy status diff check reset upgrade show-loader completions help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
