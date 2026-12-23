-- LSP configuration. Servers are on PATH from Nix (modules/home/lsp-tools).
return {
	-- LSP Configuration
	{
		"neovim/nvim-lspconfig",
		lazy = false,
		priority = 800,
		dependencies = {
			"hrsh7th/cmp-nvim-lsp",
		},
		config = function()
			vim.lsp.config("typos_lsp", {
				cmd = { "typos-lsp" },
				init_options = {
					config = vim.fn.expand("~/.config/typos/typos.toml"),
					diagnosticSeverity = "Hint",
				},
				root_markers = { ".git" },
			})
			vim.lsp.enable("typos_lsp")

			local capabilities = require("cmp_nvim_lsp").default_capabilities()

			local function on_attach(_, bufnr)
				local opts = { noremap = true, silent = true, buffer = bufnr }
				vim.keymap.set("n", "gD", vim.lsp.buf.declaration, opts)
				vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
				vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
				vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)
				vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)
			end

			-- Configure diagnostic display
			vim.diagnostic.config({
				virtual_text = {
					prefix = "●",
				},
				signs = true,
				underline = true,
				update_in_insert = false,
				severity_sort = true,
			})

			-- Server configurations using vim.lsp.config
			vim.lsp.config("ts_ls", {
				filetypes = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
				init_options = {
					preferences = {
						includeCompletionsForModuleExports = true,
						includeCompletionsForImportStatements = true,
					},
				},
				on_attach = on_attach,
				capabilities = capabilities,
			})

			vim.lsp.config("tailwindcss", {
				filetypes = {
					"html",
					"css",
					"scss",
					"javascript",
					"javascriptreact",
					"typescript",
					"typescriptreact",
					"vue",
					"svelte",
				},
				settings = {
					tailwindCSS = {
						experimental = {
							classRegex = {
								"tw`([^`]*)",
								'tw="([^"]*)',
								'tw={"([^"}]*)',
								"tw\\.\\w+`([^`]*)",
								"tw\\(.*?\\)`([^`]*)",
							},
						},
					},
				},
				on_attach = on_attach,
				capabilities = capabilities,
			})

			vim.lsp.config("nil_ls", {
				filetypes = { "nix" },
				settings = {
					["nil"] = {
						flake = {
							autoArchive = true,
							autoEvalInputs = false,
						},
					},
				},
				on_attach = on_attach,
				capabilities = capabilities,
			})

			vim.lsp.config("lua_ls", {
				settings = {
					Lua = {
						runtime = { version = "LuaJIT" },
						diagnostics = {
							globals = {},
						},
						workspace = {
							library = vim.api.nvim_get_runtime_file("", true),
							checkThirdParty = false,
						},
						telemetry = { enable = false },
					},
				},
				on_attach = on_attach,
				capabilities = capabilities,
			})

			vim.lsp.config("html", {
				on_attach = on_attach,
				capabilities = capabilities,
			})

			vim.lsp.config("cssls", {
				on_attach = on_attach,
				capabilities = capabilities,
			})

			vim.lsp.config("jsonls", {
				on_attach = on_attach,
				capabilities = capabilities,
			})

			-- Every server comes from Nix, so nothing enables them automatically.
			vim.lsp.enable({ "ts_ls", "tailwindcss", "html", "cssls", "jsonls", "lua_ls", "nil_ls" })
		end,
	},
}
