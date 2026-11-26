# jsonx

A JSON Explorer block: a JSON file as a collapsible tree, members in
document order and numbers exactly as written, with a breadcrumb and the
jq path of the selected value.

This is a local copy of the `jsonx` example from Stencil's tern-sdk
(commit `ee7f1fd`, MIT, see `LICENSE`), changed here. It is not installed
from or updated through git.

- `↑`/`↓` (or `k`/`j`), `Home`/`End`, `PageUp`/`PageDown` move.
- `→` (or `l`) expands a container or steps into it; `←` (or `h`)
  collapses it or steps out to its parent; `Enter`/`Space` toggles.
- `/` filters: type a query, and the tree keeps the rows whose member name
  or scalar value contains it (ignoring case), with their ancestors.
  `Enter` stops typing, `Backspace` on an empty query or `Escape` clears
  it. In the filtered tree, `Enter` shows the row in the full tree.
- `y` copies the jq path (`.features[3].properties["name:en"]`).
- `Y` copies the value: a string's text, a number or literal as written,
  an object or array as JSON indented two spaces.
- `c` collapses everything, `r` reloads the file, `o` opens it as text.
- Which containers are expanded, and the selected row, survive restarts.

Files up to 4 MiB open; larger ones, unreadable files and invalid JSON
get an error view (the parse error with its line and column) with **Open
as text** and **Reload**.

Ways to open it:

- **Open with › JSON Explorer** in the menu of any `*.json` or `*.geojson`
  file.
- Plain opens of `.json` files from the Files pane or the palette go to the
  explorer. **Toggle JSON explorer for .json opens** in the palette turns
  that off (and on again); the choice is kept in the plugin's `kv.json`.
  Opens with a placement (beside, split, preview) or a line number, and
  links in panes, still open the editor.
- `tern open --preview FILE.json`, through the `json-cli` plugin beside
  this one, and Nushell's `jsonx FILE`.
