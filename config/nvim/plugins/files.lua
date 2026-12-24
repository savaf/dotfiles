-- Hidden files are visible in the finder and in the tree, and so are the .env files git ignores.

-- The finder cannot show only some ignored files: it shows them all, except these folders. Alt-I hides the
-- ignored ones. Only names that are never in git: `build` or `dist` would also hide files that are.
local noise = { "node_modules", ".next", ".nuxt", ".turbo", ".pnpm-store", ".cache", ".venv", "__pycache__" }
local finder = { hidden = true, ignored = true, exclude = noise }

return {
  {
    "folke/snacks.nvim",
    opts = { picker = { sources = { files = finder, grep = finder } } },
  },
  {
    "nvim-neo-tree/neo-tree.nvim",
    opts = {
      filesystem = {
        filtered_items = { hide_dotfiles = false, hide_by_name = { ".git", ".DS_Store", "thumbs.db" }, always_show_by_pattern = { ".env*" } },
      },
    },
  },
}
