return {
  'nvim-lualine/lualine.nvim',
  config = function()
    local p = require 'core.palette'

    -- Barre épurée : pas d'aplats, pas de séparateurs ; seul le mode porte l'accent.
    local function section(fg, gui) return { fg = fg, bg = 'NONE', gui = gui } end
    local function mode(color)
      return { a = section(color, 'bold'), b = section(p.dim), c = section(p.fg), x = section(p.dim), y = section(p.dim), z = section(p.dim) }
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
        lualine_a = { { 'mode', fmt = function(str) return '● ' .. str:lower() end } },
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
