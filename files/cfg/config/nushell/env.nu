# Tern starts each shell with a minimal PATH, and Nushell does not read ~/.profile,
# so list the directories that fish's config puts on PATH, in fish's order, so each
# command resolves to the same program in both shells. Directories that fish adds but
# that do not exist here are left out. Entries already on PATH stay, after these.
let fish_paths = [
  ("~/.local/bin" | path expand --no-symlink)
  ("~/.cargo/bin" | path expand --no-symlink)
  "/usr/local/sbin"
  "/usr/local/bin"
  "/usr/sbin"
  "/usr/bin"
  "/sbin"
  "/bin"
  ("~/.t3/bin" | path expand --no-symlink)
  ("~/.opencode/bin" | path expand --no-symlink)
  ("~/.nix-profile/bin" | path expand --no-symlink)
  "/nix/var/nix/profiles/default/bin"
  ("~/go/bin" | path expand --no-symlink)
  ("~/.elan/bin" | path expand --no-symlink)
  "/usr/lib/jvm/java-17-openjdk-amd64/bin"
  ("~/.bend/bin" | path expand --no-symlink)
  ("~/.cache/npm/global/bin" | path expand --no-symlink)
  ("~/.local/share/bob/nvim-bin" | path expand --no-symlink)
  ("~/.bun/bin" | path expand --no-symlink)
  ("~/.scripts" | path expand --no-symlink)
  "/snap/bin"
]

$env.PATH = ($fish_paths ++ ($env.PATH | where {|p| $p not-in $fish_paths }))

# Color ls entries by file type with the 16 theme colors, as GNU ls does by default.
# Without LS_COLORS, Nushell uses fixed 256-color shades (light sky directories,
# a khaki box around README files) that ignore the terminal theme.
$env.LS_COLORS = "di=1;34:ln=1;36:so=1;35:pi=33:ex=1;32:bd=1;33:cd=1;33:su=37;41:sg=30;43:tw=30;42:ow=34;42:st=37;44:or=1;31:mi=1;31"

$env.GIT_PAGER = "less"

# Regenerate the init scripts on every start so they match the installed versions.
# config.nu loads them.
mkdir $nu.cache-dir
starship init nu | save -f ($nu.cache-dir | path join starship.nu)
zoxide init nushell | save -f ($nu.cache-dir | path join zoxide.nu)
