-- Language support. Here and not in :LazyExtras, which writes to a file of Omarchy's.
-- LazyVim wants its extras before one's own plugins, and warns. These do not touch the same plugins.
vim.g.lazyvim_check_order = false

return {
  { import = "lazyvim.plugins.extras.lang.docker" },
  { import = "lazyvim.plugins.extras.lang.json" },
  { import = "lazyvim.plugins.extras.lang.markdown" },
  { import = "lazyvim.plugins.extras.lang.python" },
  { import = "lazyvim.plugins.extras.lang.sql" },
  { import = "lazyvim.plugins.extras.lang.tailwind" },
  { import = "lazyvim.plugins.extras.lang.typescript" },
  { import = "lazyvim.plugins.extras.lang.vue" },
  { import = "lazyvim.plugins.extras.lang.yaml" },

  -- Omarchy turns off formatting on save.
  { "LazyVim/LazyVim", opts = function() vim.g.autoformat = true end },
}
