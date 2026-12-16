local p = require 'core.palette'
local M = {}

local function mix(a, b, t)
  local function c(h) return tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16) end
  local ar, ag, ab = c(a)
  local br, bg, bb = c(b)
  return string.format('#%02x%02x%02x', ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t)
end

function M.setup()
  vim.cmd 'highlight clear'
  if vim.fn.exists 'syntax_on' == 1 then vim.cmd 'syntax reset' end
  vim.g.colors_name = 'aquarium'
  vim.o.termguicolors = true
  vim.o.background = 'dark'

  local none = 'NONE'
  local bg = vim.g.aquarium_opaque and p.bg or none
  local raised = mix(p.bg, p.fg, 0.06) -- popups, menus
  local line = mix(p.bg, p.fg, 0.10) -- sélection légère
  local faint = mix(p.bg, p.dim, 0.5) -- guides d'indentation

  local hl = {
    -- Base ---------------------------------------------------------------
    Normal = { fg = p.fg, bg = bg },
    NormalNC = { fg = p.fg, bg = bg },
    NormalFloat = { fg = p.fg, bg = raised },
    FloatBorder = { fg = p.dim, bg = raised },
    FloatTitle = { fg = p.accent, bg = raised, bold = true },
    Cursor = { fg = p.bg, bg = p.accent },
    CursorLine = { bg = line },
    CursorLineNr = { fg = p.accent, bold = true },
    LineNr = { fg = faint },
    SignColumn = { bg = none },
    ColorColumn = { bg = line },
    VertSplit = { fg = faint },
    WinSeparator = { fg = faint },
    Folded = { fg = p.dim, bg = line },
    FoldColumn = { fg = p.dim },
    EndOfBuffer = { fg = bg == none and p.bg or p.bg },
    NonText = { fg = faint },
    Whitespace = { fg = faint },
    SpecialKey = { fg = faint },
    Visual = { bg = mix(p.bg, p.cold, 0.35) },
    VisualNOS = { bg = mix(p.bg, p.cold, 0.35) },
    Search = { fg = p.bg, bg = p.accent2 },
    IncSearch = { fg = p.bg, bg = p.accent },
    CurSearch = { fg = p.bg, bg = p.accent },
    MatchParen = { fg = p.accent, bold = true, underline = true },
    Title = { fg = p.accent, bold = true },
    Directory = { fg = p.cold },
    ErrorMsg = { fg = p.red },
    WarningMsg = { fg = p.accent2 },
    ModeMsg = { fg = p.accent, bold = true },
    MoreMsg = { fg = p.green },
    Question = { fg = p.green },
    WildMenu = { fg = p.bg, bg = p.accent },
    Conceal = { fg = p.dim },
    SpellBad = { sp = p.red, undercurl = true },
    SpellCap = { sp = p.accent2, undercurl = true },
    Pmenu = { fg = p.fg, bg = raised },
    PmenuSel = { fg = p.fg, bg = mix(p.bg, p.accent, 0.28), bold = true },
    PmenuSbar = { bg = raised },
    PmenuThumb = { bg = p.dim },
    StatusLine = { fg = p.fg, bg = none },
    StatusLineNC = { fg = p.dim, bg = none },
    TabLine = { fg = p.dim, bg = none },
    TabLineFill = { bg = none },
    TabLineSel = { fg = p.fg, bold = true },

    -- Syntaxe -------------------------------------------------------------
    Comment = { fg = p.dim, italic = true },
    Constant = { fg = p.accent },
    String = { fg = p.accent2 },
    Character = { fg = p.accent2 },
    Number = { fg = p.accent },
    Boolean = { fg = p.accent },
    Float = { fg = p.accent },
    Identifier = { fg = p.fg },
    Function = { fg = p.cold },
    Statement = { fg = p.accent },
    Conditional = { fg = p.accent },
    Repeat = { fg = p.accent },
    Label = { fg = p.accent },
    Operator = { fg = p.dim },
    Keyword = { fg = p.accent },
    Exception = { fg = p.accent },
    PreProc = { fg = p.green },
    Include = { fg = p.accent },
    Define = { fg = p.accent },
    Macro = { fg = p.green },
    Type = { fg = p.green },
    StorageClass = { fg = p.accent },
    Structure = { fg = p.green },
    Typedef = { fg = p.green },
    Special = { fg = p.cold },
    SpecialChar = { fg = p.accent2 },
    Delimiter = { fg = p.dim },
    Underlined = { underline = true },
    Error = { fg = p.red },
    Todo = { fg = p.bg, bg = p.accent2, bold = true },

    -- Treesitter ----------------------------------------------------------
    ['@variable'] = { fg = p.fg },
    ['@variable.builtin'] = { fg = p.accent, italic = true },
    ['@variable.parameter'] = { fg = mix(p.fg, p.cold, 0.35) },
    ['@variable.member'] = { fg = mix(p.fg, p.cold, 0.35) },
    ['@property'] = { fg = mix(p.fg, p.cold, 0.35) },
    ['@field'] = { fg = mix(p.fg, p.cold, 0.35) },
    ['@constant'] = { fg = p.accent },
    ['@constant.builtin'] = { fg = p.accent },
    ['@module'] = { fg = p.fg },
    ['@string'] = { fg = p.accent2 },
    ['@string.escape'] = { fg = p.green },
    ['@string.regex'] = { fg = p.green },
    ['@function'] = { fg = p.cold },
    ['@function.builtin'] = { fg = p.cold },
    ['@function.call'] = { fg = p.cold },
    ['@function.method'] = { fg = p.cold },
    ['@constructor'] = { fg = p.green },
    ['@keyword'] = { fg = p.accent },
    ['@keyword.function'] = { fg = p.accent },
    ['@keyword.return'] = { fg = p.accent },
    ['@keyword.operator'] = { fg = p.accent },
    ['@operator'] = { fg = p.dim },
    ['@punctuation'] = { fg = p.dim },
    ['@punctuation.bracket'] = { fg = p.dim },
    ['@punctuation.delimiter'] = { fg = p.dim },
    ['@type'] = { fg = p.green },
    ['@type.builtin'] = { fg = p.green, italic = true },
    ['@tag'] = { fg = p.accent },
    ['@tag.attribute'] = { fg = mix(p.fg, p.cold, 0.35) },
    ['@tag.delimiter'] = { fg = p.dim },
    ['@comment'] = { fg = p.dim, italic = true },
    ['@markup.heading'] = { fg = p.accent, bold = true },
    ['@markup.link'] = { fg = p.cold, underline = true },
    ['@markup.strong'] = { bold = true },
    ['@markup.italic'] = { italic = true },

    -- LSP / diagnostics -----------------------------------------------------
    DiagnosticError = { fg = p.red },
    DiagnosticWarn = { fg = p.accent2 },
    DiagnosticInfo = { fg = p.cold },
    DiagnosticHint = { fg = p.green },
    DiagnosticUnderlineError = { sp = p.red, undercurl = true },
    DiagnosticUnderlineWarn = { sp = p.accent2, undercurl = true },
    DiagnosticUnderlineInfo = { sp = p.cold, undercurl = true },
    DiagnosticUnderlineHint = { sp = p.green, undercurl = true },
    DiagnosticVirtualTextError = { fg = mix(p.bg, p.red, 0.7) },
    DiagnosticVirtualTextWarn = { fg = mix(p.bg, p.accent2, 0.7) },
    DiagnosticVirtualTextInfo = { fg = mix(p.bg, p.cold, 0.7) },
    DiagnosticVirtualTextHint = { fg = mix(p.bg, p.green, 0.7) },
    LspReferenceText = { bg = line },
    LspReferenceRead = { bg = line },
    LspReferenceWrite = { bg = line },

    -- Diff / git ------------------------------------------------------------
    DiffAdd = { bg = mix(p.bg, p.green, 0.18) },
    DiffChange = { bg = mix(p.bg, p.cold, 0.18) },
    DiffDelete = { bg = mix(p.bg, p.red, 0.18) },
    DiffText = { bg = mix(p.bg, p.cold, 0.35) },
    GitSignsAdd = { fg = p.green },
    GitSignsChange = { fg = p.cold },
    GitSignsDelete = { fg = p.red },

    -- Indent guides -----------------------------------------------------------
    IblIndent = { fg = faint },
    IblScope = { fg = p.dim },

    -- Completion (nvim-cmp) ---------------------------------------------------
    CmpItemAbbr = { fg = p.fg },
    CmpItemAbbrMatch = { fg = p.accent, bold = true },
    CmpItemAbbrMatchFuzzy = { fg = p.accent },
    CmpItemAbbrDeprecated = { fg = p.dim, strikethrough = true },
    CmpItemMenu = { fg = p.dim },
    CmpItemKind = { fg = p.cold },

    -- Telescope -----------------------------------------------------------------
    TelescopeNormal = { fg = p.fg, bg = none },
    TelescopeBorder = { fg = p.dim, bg = none },
    TelescopePromptNormal = { fg = p.fg, bg = none },
    TelescopePromptBorder = { fg = p.dim, bg = none },
    TelescopePromptTitle = { fg = p.accent, bold = true },
    TelescopePromptPrefix = { fg = p.accent },
    TelescopeResultsTitle = { fg = p.dim },
    TelescopePreviewTitle = { fg = p.cold },
    TelescopeSelection = { fg = p.fg, bg = mix(p.bg, p.accent, 0.22), bold = true },
    TelescopeSelectionCaret = { fg = p.accent },
    TelescopeMatching = { fg = p.accent, bold = true },
    TelescopeMultiSelection = { fg = p.accent2 },

    -- Neo-tree --------------------------------------------------------------------
    NeoTreeNormal = { fg = p.fg, bg = none },
    NeoTreeNormalNC = { fg = p.fg, bg = none },
    NeoTreeEndOfBuffer = { fg = p.bg, bg = none },
    NeoTreeWinSeparator = { fg = faint, bg = none },
    NeoTreeRootName = { fg = p.accent, bold = true },
    NeoTreeDirectoryName = { fg = p.fg },
    NeoTreeDirectoryIcon = { fg = p.cold },
    NeoTreeFileName = { fg = p.fg },
    NeoTreeIndentMarker = { fg = faint },
    NeoTreeExpander = { fg = p.dim },
    NeoTreeDotfile = { fg = p.dim },
    NeoTreeGitAdded = { fg = p.green },
    NeoTreeGitModified = { fg = p.accent2 },
    NeoTreeGitDeleted = { fg = p.red },
    NeoTreeGitUntracked = { fg = p.green },
    NeoTreeGitConflict = { fg = p.red, bold = true },
    NeoTreeFloatBorder = { fg = p.dim },
    NeoTreeTitleBar = { fg = p.bg, bg = p.accent },

    -- Alpha (écran d'accueil) --------------------------------------------------------
    AlphaHeader = { fg = p.accent },
    AlphaButtons = { fg = p.fg },
    AlphaShortcut = { fg = p.accent2 },
    AlphaFooter = { fg = p.dim },

    -- Fidget / todo-comments ----------------------------------------------------------
    FidgetTitle = { fg = p.accent },
    FidgetTask = { fg = p.dim },
  }

  for group, spec in pairs(hl) do
    vim.api.nvim_set_hl(0, group, spec)
  end

  -- Terminal intégré : mêmes ANSI que kitty
  local ansi = { '#161618', p.red, p.green, p.accent2, p.cold, p.accent, p.cold, p.fg, p.dim, p.red, p.green, p.accent2, p.cold, p.accent, p.cold, p.fg }
  for i, c in ipairs(ansi) do
    vim.g['terminal_color_' .. (i - 1)] = c
  end
end

return M
