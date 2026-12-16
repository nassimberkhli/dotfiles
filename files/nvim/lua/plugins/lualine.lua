return {
  'nvim-lualine/lualine.nvim',
  config = function()
    local p = require 'core.palette'

    -- Barre en blocs : fond sombre, mode coloré, branche et position sur ardoise.
    local base, panel = '#16161a', '#23232a'
    local function mode(color)
      return {
        a = { fg = p.bg, bg = color, gui = 'bold' },
        b = { fg = p.fg, bg = panel },
        c = { fg = p.fg, bg = base },
        x = { fg = p.dim, bg = base },
        y = { fg = p.fg, bg = panel },
        z = { fg = p.bg, bg = p.accent2, gui = 'bold' },
      }
    end
    local theme = {
      normal = mode(p.accent),
      insert = mode(p.green),
      visual = mode(p.cold),
      replace = mode(p.red),
      command = mode(p.accent2),
      inactive = mode(p.dim),
    }

    require('lualine').setup {
      options = {
        theme = theme,
        icons_enabled = true,
        section_separators = { left = '', right = '' },
        component_separators = { left = '', right = '' },
        disabled_filetypes = { 'alpha', 'neo-tree' },
        always_divide_middle = true,
        globalstatus = true,
      },
      sections = {
        lualine_a = { 'mode' },
        lualine_b = { { 'branch', icon = '' } },
        lualine_c = { { 'filename', file_status = true, path = 0, symbols = { modified = ' ●', readonly = ' ' } } },
        lualine_x = {
          {
            'diagnostics',
            sources = { 'nvim_diagnostic' },
            sections = { 'error', 'warn' },
            symbols = { error = ' ', warn = ' ', info = ' ', hint = ' ' },
            colored = true,
            diagnostics_color = { error = { fg = p.red }, warn = { fg = p.accent2 } },
            update_in_insert = false,
            always_visible = false,
          },
          {
            'diff',
            colored = true,
            diff_color = { added = { fg = p.green }, modified = { fg = p.cold }, removed = { fg = p.red } },
            symbols = { added = '+', modified = '~', removed = '-' },
          },
          'filetype',
        },
        lualine_y = { 'location' },
        lualine_z = { 'progress' },
      },
      inactive_sections = {
        lualine_c = { { 'filename', path = 1 } },
        lualine_x = { 'location' },
      },
      tabline = {},
      extensions = { 'fugitive' },
    }
  end,
}
