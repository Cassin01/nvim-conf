-- local root = vim.fn.fnamemodify("./.repro", ":p")
--
-- -- set stdpaths to use .repro
-- for _, name in ipairs({ "config", "data", "state", "cache" }) do
--   vim.env[("XDG_%s_HOME"):format(name:upper())] = root .. "/" .. name
-- end

-- bootstrap lazy
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
    vim.fn.system({
        "git",
        "clone",
        "--filter=blob:none",
        "--branch=stable",
        "https://github.com/folke/lazy.nvim.git",
        lazypath,
    })
end

local hotpotpath = vim.fn.stdpath("data") .. "/lazy/hotpot.nvim"
if not vim.loop.fs_stat(hotpotpath) then
    vim.fn.system({
        "git",
        "clone",
        "--filter=blob:none",
        "https://github.com/rktjmp/hotpot.nvim.git",
        hotpotpath,
    })
    -- v2 rejects this config. Keep in step with fnl/plugs.fnl.
    -- `clone --branch` with a tag would leave out origin/HEAD, which lazy.nvim needs.
    vim.fn.system({ "git", "-C", hotpotpath, "checkout", "--quiet", "v1.0.0" })
end

vim.opt.runtimepath:prepend({ lazypath, hotpotpath })
vim.loader.enable()
require("hotpot")

if _G["__kaza"] == nil then
    require("kaza").setup()
end

require("core.opt")

-- install plugins
require("lazy").setup(require("plugs"))

-- my settings
require("setup")

-- vim.cmd([[colorscheme tokyonight]])
-- vim.cmd([[colorscheme lunaperche]])
-- vim.cmd([[colorscheme nord]])
-- vim.cmd([[colorscheme nova]])
-- vim.cmd([[colorscheme neon]])
-- 'background' is already set from the terminal's OSC 11 reply here (Nvim's startup default).
local function apply_colorscheme()
    vim.cmd.colorscheme(vim.o.background == "light" and "github_light_high_contrast" or "fluoromachine")
end
apply_colorscheme()
-- A reply arriving after startup updates 'background' via Nvim's own TermResponse handler.
vim.api.nvim_create_autocmd("TermResponse", {
    callback = function(ev)
        if ev.data.sequence:match("^\27%]11;") then
            vim.schedule(apply_colorscheme)
        end
    end,
})
-- vim.cmd([[colorscheme Tomorrow]])
-- vim.cmd([[colorscheme default]])

-- vim.cmd([[set background=light]])
-- vim.cmd([[colorscheme morning]])
-- vim.cmd([[colorscheme fluoromachine]]) -- default
