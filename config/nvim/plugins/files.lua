-- Hidden files are visible in the finder and in the tree, and so are the .env files git ignores.

-- The finder cannot show only some ignored files: it shows them all, except these folders.
local noise = {
  ".git", "node_modules", "dist", "build", "coverage", ".next", ".nuxt", ".turbo", ".pnpm-store",
  ".cache", ".venv", "__pycache__",
}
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
        filtered_items = { hide_dotfiles = false, hide_by_name = { ".git" }, always_show_by_pattern = { ".env*" } },
      },
    },
  },
}
