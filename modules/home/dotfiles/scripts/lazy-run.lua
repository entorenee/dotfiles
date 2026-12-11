-- Headless driver for dot-sync and dot-bump: `nvim --headless -c "luafile …"`.
-- `+Lazy! <cmd> +qa` exits 0 even when tasks fail, and :TSUpdate returns
-- before parsers compile, so this waits on each step and sets the exit code.
--
-- DOT_LAZY_MODE=restore|update; DOT_MASON=1 adds a Mason update.
-- Exit: 0 ok, 1 plugin errors, 2 treesitter, 3 Mason, 4 bad mode.
-- Every step runs; the first failure's code wins.

local code = 0
local function fail(n, msg)
	io.stderr:write("lazy-run: " .. msg .. "\n")
	if code == 0 then
		code = n
	end
end

local mode = vim.env.DOT_LAZY_MODE
if mode ~= "restore" and mode ~= "update" then
	fail(4, "DOT_LAZY_MODE must be restore or update, got " .. tostring(mode))
else
	-- Headless, Lazy streams git output instead of logging it, and so never
	-- marks a failed git step as an error. Turn that off so has_errors works.
	require("lazy.core.config").options.headless.process = false
	require("lazy")[mode]({ wait = true, show = false })

	local Plugin = require("lazy.core.plugin")
	for name, plugin in pairs(require("lazy.core.config").plugins) do
		if Plugin.has_errors(plugin) then
			for _, task in ipairs(plugin._.tasks or {}) do
				if task:has_errors() then
					fail(1, name .. ": " .. task:output(vim.log.levels.ERROR))
				end
			end
		end
	end

	-- 5 minutes, upstream's documented bound for scripted installs.
	local ok, res = pcall(function()
		return require("nvim-treesitter").update():wait(300000)
	end)
	if not ok or res == false then
		fail(2, "treesitter parser update failed: " .. tostring(res))
	end

	if vim.env.DOT_MASON == "1" then
		local failed = {}
		require("mason-registry"):on("package:install:failed", function(pkg)
			table.insert(failed, pkg and pkg.name or "?")
		end)
		vim.cmd("MasonToolsUpdateSync")
		if #failed > 0 then
			fail(3, "Mason packages failed: " .. table.concat(failed, ", "))
		end
	end
end

if code == 0 then
	vim.cmd("qall!")
else
	vim.cmd("cquit " .. code)
end
