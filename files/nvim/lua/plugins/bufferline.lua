return {
	"akinsho/bufferline.nvim",
	dependencies = {
		"moll/vim-bbye",
		"nvim-tree/nvim-web-devicons",
	},
	config = function()
		local p = require("core.palette")

		require("bufferline").setup({
			options = {
				mode = "buffers",
				themable = true,
				numbers = "none",
				close_command = "Bdelete! %d",
				buffer_close_icon = "󰅖",
				close_icon = "󰅖",
				path_components = 1,
				modified_icon = "●",
				left_trunc_marker = "",
				right_trunc_marker = "",
				max_name_length = 30,
				max_prefix_length = 30,
				tab_size = 21,
				diagnostics = false,
				diagnostics_update_in_insert = false,
				color_icons = true,
				show_buffer_icons = true,
				show_buffer_close_icons = true,
				show_close_icon = true,
				persist_buffer_sort = true,
				separator_style = { "", "" },
				enforce_regular_tabs = true,
				always_show_bufferline = true,
				show_tab_indicators = false,
				indicator = {
					style = "none",
				},
				icon_pinned = "󰐃",
				minimum_padding = 1,
				maximum_padding = 5,
				maximum_length = 15,
				sort_by = "insert_at_end",
			},
			highlights = (function()
				-- Onglets transparents : seul le buffer actif est en blanc, le reste en ardoise.
				local h = {
					fill = { bg = "NONE" },
					background = { fg = p.dim, bg = "NONE" },
					buffer_visible = { fg = p.dim, bg = "NONE" },
					buffer_selected = { fg = p.fg, bg = "NONE", bold = true, italic = false },
					separator = { fg = p.dim, bg = "NONE" },
					separator_visible = { fg = p.dim, bg = "NONE" },
					separator_selected = { fg = p.dim, bg = "NONE" },
					close_button = { fg = p.dim, bg = "NONE" },
					close_button_visible = { fg = p.dim, bg = "NONE" },
					close_button_selected = { fg = p.accent, bg = "NONE" },
					modified = { fg = p.accent2, bg = "NONE" },
					modified_visible = { fg = p.accent2, bg = "NONE" },
					modified_selected = { fg = p.accent, bg = "NONE" },
					duplicate = { fg = p.dim, bg = "NONE" },
					duplicate_visible = { fg = p.dim, bg = "NONE" },
					duplicate_selected = { fg = p.fg, bg = "NONE" },
					indicator_selected = { fg = p.accent, bg = "NONE" },
					tab = { fg = p.dim, bg = "NONE" },
					tab_selected = { fg = p.fg, bg = "NONE" },
					tab_close = { fg = p.dim, bg = "NONE" },
					offset_separator = { fg = p.dim, bg = "NONE" },
				}
				return h
			end)(),
		})
	end,
}
