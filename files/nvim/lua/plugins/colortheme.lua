-- Thème « aquarium » : fond transparent, une seule couleur d'accent (orange koï),
-- le reste en blanc cassé / ardoise. Les couleurs viennent de core/palette.lua
-- (généré par ~/.config/color.sh).
return {
  {
    'shaunsingh/nord.nvim', -- gardé uniquement pour ne pas casser lazy-lock
    enabled = false,
  },
  {
    name = 'aquarium',
    dir = vim.fn.stdpath 'config',
    lazy = false,
    priority = 1000,
    config = function()
      local function apply()
        require('core.aquarium').setup()
      end
      apply()
      vim.api.nvim_create_autocmd('ColorScheme', { callback = function() vim.schedule(apply) end })
      vim.keymap.set('n', '<leader>bg', function()
        vim.g.aquarium_opaque = not vim.g.aquarium_opaque
        apply()
      end, { noremap = true, silent = true, desc = 'Toggle transparent background' })
    end,
  },
}
