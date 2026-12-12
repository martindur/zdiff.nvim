# zdiff.nvim

A small Git diff viewer for Neovim, inspired by
[Zed's](https://zed.dev) multi-buffer diff view. Review changes across files
in one buffer, expand their patches, and jump to source lines. Native motions,
search, and operators work on the diff text, with optional Treesitter highlighting.

The plugin no longer uses `setup()`. If you're upgrading, see [Migration](#migration).

![Expanded Lua diff with Treesitter highlighting in Tokyo Night](doc/images/expanded.png)

## Requirements

- Neovim >= 0.9.0
- Git
- Optional: Treesitter parsers and highlight queries for syntax highlighting.
  [treebox](https://github.com/martindur/treebox) is a simple CLI for managing parsers.

## Installation

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "martindur/zdiff.nvim",
  cmd = "Zdiff",
  keys = {
    { "<leader>zd", "<cmd>Zdiff<cr>", desc = "Zdiff (uncommitted)" },
    { "<leader>zD", "<cmd>Zdiff main<cr>", desc = "Zdiff (vs main)" },
  },
}
```

No `setup()` call is needed.

## Usage

```vim
:Zdiff
:Zdiff main
:Zdiff! main
```

`:Zdiff` shows uncommitted changes. Pass any Git ref to compare from its merge
base with `HEAD`, including staged, unstaged, and untracked changes. Add `!` to
compare with the ref itself instead, for example with a snapshot commit that is
not an ancestor of `HEAD`.

![File overview showing modified, added, deleted, renamed, and untracked files](doc/images/overview.png)

Inside the diff buffer:

| Command | Action |
| --- | --- |
| `:ZdiffToggle` | Toggle the file under the cursor |
| `:ZdiffOpen` | Open the source location under the cursor |
| `:ZdiffRefresh` | Reload the current comparison |

Use `<C-o>` to return after opening a source line.

## Keymaps

Choose your own buffer-local mappings. For example:

```lua
vim.api.nvim_create_autocmd("FileType", {
  pattern = "zdiff",
  callback = function(event)
    local opts = { buffer = event.buf, silent = true }

    vim.keymap.set("n", "<CR>", "<cmd>ZdiffOpen<cr>", opts)
    vim.keymap.set("n", "<Tab>", "<cmd>ZdiffToggle<cr>", opts)
    vim.keymap.set("n", "R", "<cmd>ZdiffRefresh<cr>", opts)
    vim.keymap.set("n", "q", "<cmd>bdelete<cr>", opts)

    -- Switch between uncommitted changes and comparison against main.
    vim.keymap.set("n", "m", function()
      if vim.b.zdiff.base == "" then
        vim.cmd("Zdiff main")
      else
        vim.cmd("Zdiff")
      end
    end, opts)
  end,
})
```

The plugin defines no default mappings. See `:help zdiff` for more configuration
examples.

## Development

```sh
make test
make gallery
make screenshots
make format
make lint
```

Requires plenary.nvim for tests, StyLua for formatting, and luacheck for linting.
See [development notes](tests/README.md) for the gallery and screenshot dependencies.

## License

MIT

## Migration

```lua
{
  "martindur/zdiff.nvim",
  tag = "legacy",
  opts = {}, -- Keep your existing options here.
}
```

Pin `legacy` to keep the previous version and configuration, then update zdiff
through your plugin manager.

To use the current version, remove `setup()` calls and lazy.nvim's `opts`,
and add the [buffer mappings](#keymaps) you want. Existing `setup()` calls
ignore options and warn once per session. Refresh with `:ZdiffRefresh` or by
reopening `:Zdiff`.
