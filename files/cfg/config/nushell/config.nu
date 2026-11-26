$env.config.show_banner = false

# Use Starship for the prompt. env.nu generates this file, and starship.toml (written
# by ~/.scripts/my-starship) marks Nushell prompts with "nu".
use ($nu.cache-dir | path join starship.nu)

# zoxide adds z and zi. env.nu generates this file.
source ($nu.cache-dir | path join zoxide.nu)

# `nvim` reuses a Neovim already open in the same Tern session. Load it before the
# `n` alias so the alias points to this wrapper.
source nvim.nu

$env.VIRTUAL_ENV_DISABLE_PROMPT = true

# Open a JSON file in Tern's JSON Explorer (the jsonx and json-cli Tern plugins).
def jsonx [file: path] {
  ^tern open --preview $file
}

# Log uv in to the private gen-ai-internal and gen-ai-external indexes with one gcloud
# token. The token expires in about an hour. Port of uv-glsdk in fish/lib/05_aliases.fish.
def --env uv-glsdk [] {
  let token = ^gcloud auth print-access-token | str trim

  $env.UV_INDEX_GEN_AI_INTERNAL_USERNAME = "oauth2accesstoken"
  $env.UV_INDEX_GEN_AI_INTERNAL_PASSWORD = $token
  $env.UV_INDEX_GEN_AI_EXTERNAL_USERNAME = "oauth2accesstoken"
  $env.UV_INDEX_GEN_AI_EXTERNAL_PASSWORD = $token
  print "uv auth configured (expires in ~1 hour)"
}

# Log Poetry in to the private gen-ai-internal and gen-ai indexes with one gcloud token.
# Port of poetry-glsdk in fish/lib/05_aliases.fish.
def --env poetry-glsdk [] {
  let token = ^gcloud auth print-access-token | str trim

  $env.POETRY_HTTP_BASIC_GEN_AI_INTERNAL_USERNAME = "oauth2accesstoken"
  $env.POETRY_HTTP_BASIC_GEN_AI_INTERNAL_PASSWORD = $token
  $env.POETRY_HTTP_BASIC_GEN_AI_USERNAME = "oauth2accesstoken"
  $env.POETRY_HTTP_BASIC_GEN_AI_PASSWORD = $token
  print "poetry auth configured (expires in ~1 hour)"
}


def lsi [pattern: string, dir: path = "."] {
  ls $dir | where ($it.name | path basename) =~ ("(?i)" + $pattern)
}

alias a = overlay use .venv/bin/activate.nu


# Network shortcuts, matching the fish aliases.
alias nn = nmtui-connect
alias rn = sudo systemctl restart NetworkManager
alias n = nvim
alias nf = ^nvim
alias l = eza -1
alias ll = eza -l
alias lt = eza --tree
alias lg = lazygit
alias p8 = ping 8.8.8.8
alias p = python

