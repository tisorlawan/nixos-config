# In a Tern pane, `nvim` or `nvim FILE` reuses a Neovim that already runs in another pane of the
# same Tern session with the same working directory: FILE opens there and Tern switches to that
# pane. Neovim's own working directory is compared, which can differ from its shell's.
# Flags, several files, no match, or no Tern start a new Neovim as usual.
# Port of fish/functions/nvim.fish.
def --wrapped nvim [...args] {
  let reusable = (
    $env.TERN_PANE? != null
    and ($args | length) <= 1
    and not ($args | any {|a| $a =~ '^[-+]' })
  )
  let target = if $reusable { find-tern-nvim } else { null }

  if $target == null {
    ^nvim ...$args
  } else {
    if ($args | length) == 1 {
      "" | ^nvim --headless --server $target.socket --remote ($args.0 | path expand)
    }

    ^tern focus $target.pane | ignore
  }
}

# Returns {socket, pane} for a Neovim in another pane of this Tern session whose working
# directory matches $env.PWD, or null if there is none.
def find-tern-nvim [] {
  let pane = $env.TERN_PANE
  let session_panes = (
    ^tern ls --json
    | from json
    | get sessions
    | where {|s| $pane in ($s.tabs.blocks | flatten | get id | each { into string }) }
    | get tabs | flatten | get blocks | flatten | get id | each { into string }
  )
  let cwd = $env.PWD | path expand

  # Ask each Neovim server for "CWD PANE". The client runs --headless with stdin from a pipe.
  # Without --headless, a client started from an interactive shell writes its answer to the
  # terminal, not stdout, and under timeout it is stopped for touching the terminal from the
  # background and hangs. A Neovim that has exited leaves a socket that refuses the
  # connection, so the client prints nothing.
  glob ($env.XDG_RUNTIME_DIR | path join 'nvim.*.0')
  | each {|socket|
      let expr = 'getcwd() .. " " .. $TERN_PANE'

      "" | ^timeout --foreground 1 nvim --headless --server $socket --remote-expr $expr
      | complete
      | get stdout
      | parse --regex '^(?<cwd>.*) (?<pane>\d+)$'
      | insert socket $socket
    }
  | flatten
  | where {|n| $n.pane != $pane and $n.pane in $session_panes and ($n.cwd | path expand) == $cwd }
  | get 0?
}
