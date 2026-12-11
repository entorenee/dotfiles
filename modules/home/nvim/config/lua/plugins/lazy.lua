-- Plugin manager setup and plugin loading
local uv = vim.uv or vim.loop

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not uv.fs_stat(lazypath) then
	vim.fn.system({
		"git",
		"clone",
		"--filter=blob:none",
		"https://github.com/folke/lazy.nvim.git",
		"--branch=stable",
		lazypath,
	})
end
vim.opt.rtp:prepend(lazypath)

-- On immutable hosts ~/.config/nvim is a read-only Nix store path, so lazy
-- cannot write its lockfile beside the config. Keep it in the state dir there,
-- re-copied from the repo copy (0444 in the store) whenever they differ: the
-- store copy is the truth, so a rebuild with new pins must reach the state dir.
local configdir = vim.fn.stdpath("config")
local lockfile = configdir .. "/lazy-lock.json"
if not uv.fs_access(configdir, "W") then
	local statedir = vim.fn.stdpath("state")
	local statelock = statedir .. "/lazy-lock.json"
	local function read(path)
		local f = io.open(path, "rb")
		if not f then
			return nil
		end
		local data = f:read("*a")
		f:close()
		return data
	end
	if read(statelock) ~= read(lockfile) then
		vim.fn.mkdir(statedir, "p")
		if uv.fs_copyfile(lockfile, statelock) then
			uv.fs_chmod(statelock, tonumber("644", 8))
		end
	end
	lockfile = statelock
end

-- Load all plugin configurations
require("lazy").setup({
	{ import = "plugins.lsp" },
	{ import = "plugins.ui" },
	{ import = "plugins.editor" },
	{ import = "plugins.completion" },
	{ import = "plugins.languages" },
}, {
	lockfile = lockfile,
})

vim.cmd("colorscheme tokyonight-night")
