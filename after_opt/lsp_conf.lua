local lspconfig = require("lspconfig")
require("mason").setup()
require("mason-lspconfig").setup({
    ensure_installed = {"gopls"},
})

-- local default_on_attach = function(client)
-- --     -- require("mappings").keys_lsp()
--     client.resolved_capabilities.document_formatting = false
--     client.resolved_capabilities.document_range_formatting = false
-- end
local navic = require("nvim-navic")
local nmap = function(bufnr)
    return function(keys, func, desc)
        if desc then
            desc = "[lsp]" .. desc
        end
        vim.keymap.set("n", keys, func, { buffer = bufnr, desc = desc })
    end
end
local default_on_attach = function(client, bufnr)
    print("LSP attached: " .. client.name)
    if client.server_capabilities.documentSymbolProvider then
        navic.attach(client, bufnr)
    end
    local nmap_ = nmap(bufnr)
    nmap_("sd", vim.lsp.buf.definition, "definition")
    nmap_("si", vim.lsp.buf.implementation, "implementation")
    nmap_("sy", vim.lsp.buf.type_definition, "type definition")
    nmap_("sK", vim.lsp.buf.hover, "hover")
    nmap_("sD", vim.lsp.buf.declaration, "declaration")
    nmap_("s<C-k>", vim.lsp.buf.signature_help, "signature_help")
    nmap_("sa", vim.lsp.buf.code_action, "code_action")
    nmap_("sr", vim.lsp.buf.references, "references")
    nmap_("sR", require("telescope.builtin").lsp_references, "references")
    nmap_("sq", vim.diagnostic.setqflist, "set_qflist")
    nmap_("swl", function()
        print(vim.inspect(vim.lsp.buf.list_workspace_folders()))
    end, "list_workspace_folders")
    if client.server_capabilities.documentFormattingProvider then
        local format = function()
            vim.lsp.buf.format({ timeout_ms = 2000 })
        end
        nmap_("sf", format, "format")
    end
    nmap_("<Space>td", require("telescope.builtin").lsp_document_symbols, "lsp document symbol")
    nmap_("<Space>tw", require("telescope.builtin").lsp_dynamic_workspace_symbols, "lsp workspace symbols")

    -- ubnzv/virtual-types.nvim
    require("virtualtypes").on_attach()
end
local default_capabilities = require("cmp_nvim_lsp").default_capabilities()
-- default_capabilities.offsetEncoding = { "utf-8", "utf-16" }

lspconfig.util.default_config = vim.tbl_extend("force", lspconfig.util.default_config, {
    -- on_attach = default_on_attach,
    capabilities = default_capabilities,
})


-- on_attachが実行されるより先にLSPがアタッチされたタイミングで発火する
-- WARN: LspAttachよりも後に実行される可能性がある
vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("lsp_attached_", { clear = true }),
    callback = function(ev)
        vim.bo[ev.buf].omnifunc = "v:lua.vim.lsp.omnifunc"
        local client = vim.lsp.get_client_by_id(ev.data.client_id)
        if client == nil then
            return
        end
        -- Special handling for sqls
        if client.name == "sqls" then
            require("sqls").on_attach(client, ev.buf)
        end
        default_on_attach(client, ev.buf)
    end,
})

vim.lsp.config('lua_ls', {
    settings = {
        Lua = {
            runtime = {
                version = "LuaJIT",
            },
            diagnostics = {
                globals = { "vim", "use", "require" },
            },
            workspace = {
                checkThirdParty = false, -- Stop ask to configure my work environment.
                library = vim.api.nvim_get_runtime_file("", true),
            },
            telemetry = {
                enable = false,
            },
            format = {
                enable = true,
                -- Put format options here
                -- NOTE: the value should be STRING!!
                defaultConfig = {
                    indent_style = "space",
                    indent_size = "2",
                },
            },
        },
    },
})

vim.lsp.config('gopls', {
    settings = {
        gopls = {
            analyses = {
                unusedparams = true,
                ST1000 = false,
            },
            staticcheck = true,
            gofumpt = true,
        },
    },
})

vim.lsp.config('rust_analyzer', {
    -- rustup's proxy runs the rust-analyzer of the project's toolchain (RUSTUP_TOOLCHAIN via mise).
    -- Mason's build is prepended to PATH and lags behind cargo, which breaks `cargo metadata`.
    cmd = { vim.fn.expand("~/.cargo/bin/rust-analyzer") },
    settings = {
        ["rust-analyzer"] = {
            assist = {
                importGranularity = "module",
                importPrefix = "by_self",
            },
            cargo = {
                loadOutDirsFromCheck = true,
            },
            procMacro = {
                enable = false,
            },
            checkOnSave = true,
            check = {
                command = "clippy",
            },
            diagnostics = {
                disabled = { "unresolved-proc-macro", "macro-error" },
            },
        },
    },
})

-- Both TypeScript servers can run code found in the project, so that needs the user's consent, which Nvim keeps in
-- its |trust| list. The answer is cached so that both servers act on the same one, and "ignore" lasts one session.
local trusted_roots = {}
local function is_trusted(root)
    if trusted_roots[root] == nil then
        local has_project_ts = vim.iter({
            "node_modules/.bin/tsc",
            "node_modules/.bin/typescript-language-server",
            ".yarn/sdks/typescript",
        }):any(function(path)
            return vim.uv.fs_stat(vim.fs.joinpath(root, path)) ~= nil
        end)
        if has_project_ts then
            vim.api.nvim_echo({ { "Allow running this project's own TypeScript tools?" } }, false, {})
        end
        trusted_roots[root] = has_project_ts and vim.secure.read(root) == true
    end
    return trusted_roots[root]
end

-- TypeScript 7 is native and ships no tsserver.js, so ts_ls silently falls back to the
-- older TS bundled with typescript-language-server and reports errors the project's
-- compiler does not. Projects pinning TS 7+ use its own `tsc --lsp` instead.
local function project_tsc(root)
    return vim.fs.joinpath(root, "node_modules/.bin/tsc")
end

local native_tsc_cache = {}
local function has_native_tsc(root)
    if native_tsc_cache[root] == nil then
        local bin = project_tsc(root)
        local ok = false
        if is_trusted(root) and vim.fn.executable(bin) == 1 then
            local out = vim.system({ bin, "--version" }, { text = true }):wait()
            local version = vim.version.parse(out.stdout or "")
            ok = out.code == 0 and version ~= nil and version.major >= 7
        end
        native_tsc_cache[root] = ok
    end
    return native_tsc_cache[root]
end

-- Both servers use ts_ls's root detection and split the roots between them. tsc's
-- upstream root_dir/cmd are not reused: they share a module-local binary cache that
-- vim.lsp.config() overrides reload, which leaves cmd launching a bare `tsc`.
local ts_ls_root_dir = vim.lsp.config.ts_ls.root_dir

-- In untrusted projects ts_ls is pinned to Mason's server and the TypeScript bundled with it. Upstream's cmd prefers
-- the project's server, and the server prefers the project's tsserver.js unless given a valid tsserver.path.
local ts_ls_cmd = vim.lsp.config.ts_ls.cmd
local mason_ts_modules = require("mason-registry").get_package("typescript-language-server"):get_install_path()
    .. "/node_modules"
local mason_ts_ls = mason_ts_modules .. "/.bin/typescript-language-server"
local mason_tsserver = mason_ts_modules .. "/typescript/lib/tsserver.js"

local function can_run_ts_ls(root)
    if is_trusted(root) or (vim.fn.executable(mason_ts_ls) == 1 and vim.uv.fs_stat(mason_tsserver)) then
        return true
    end
    vim.notify_once("ts_ls: untrusted projects need `:MasonInstall typescript-language-server`", vim.log.levels.WARN)
    return false
end

vim.lsp.config('tsc', {
    cmd = function(dispatchers, config)
        return vim.lsp.rpc.start({ project_tsc(config.root_dir), "--lsp", "--stdio" }, dispatchers)
    end,
    root_dir = function(bufnr, on_dir)
        ts_ls_root_dir(bufnr, function(root)
            if has_native_tsc(root) then
                on_dir(root)
            end
        end)
    end,
})

vim.lsp.config('ts_ls', {
    cmd = function(dispatchers, config)
        if is_trusted(config.root_dir) then
            return ts_ls_cmd(dispatchers, config)
        end
        return vim.lsp.rpc.start({ mason_ts_ls, "--stdio" }, dispatchers)
    end,
    before_init = function(params, config)
        if not is_trusted(config.root_dir) then
            params.initializationOptions = vim.tbl_deep_extend("force", params.initializationOptions or {}, {
                tsserver = { path = mason_tsserver },
            })
        end
    end,
    root_dir = function(bufnr, on_dir)
        ts_ls_root_dir(bufnr, function(root)
            if not has_native_tsc(root) and can_run_ts_ls(root) then
                on_dir(root)
            end
        end)
    end,
    init_options = {
        plugins = {
            {
                name = "@vue/typescript-plugin",
                location = require("mason-registry").get_package("vue-language-server"):get_install_path()
                    .. "/node_modules/@vue/language-server/node_modules/@vue/typescript-plugin",
                languages = { "javascript", "typescript", "vue" },
            },
        },
    },
    filetypes = { "typescript", "javascript", "javascriptreact", "typescriptreact", "vue" },
})

vim.lsp.config('volar', {
    root_dir = lspconfig.util.root_pattern({ "package.json" }),
    single_file_support = true,
    init_options = {
        vue = {
            hybridMode = true,
        },
    },
})

vim.lsp.config('denols', {
    single_file_support = false,
    root_dir = lspconfig.util.root_pattern("denops", "deno.json"),
    init_options = {
        lint = true,
        unstable = true,
    },
})

-- black/isort/mypy live in mason's pylsp venv, not as Neovim plugins.
-- A mason reinstall of python-lsp-server wipes them; reinstall with:
--   ~/.local/share/nvim/mason/packages/python-lsp-server/venv/bin/pip install \
--     python-lsp-black python-lsp-isort pylsp-mypy
vim.lsp.config('pylsp', {
    settings = {
        pylsp = {
            plugins = {
                jedi_symbols = {
                    enabled = true,
                    all_scopes = true,
                    include_import_symbols = true,
                },
                jedi_hover = {
                    enabled = true,
                },
                isort = {
                    profile = "black",
                },
                pylsp_mypy = {
                    enabled = true,
                    live_mode = false, -- diagnostics refresh on write
                    dmypy = true, -- daemon; mutually exclusive with live_mode
                    -- ponytail: blanket ignore-missing-imports. Drop it once a project
                    -- ships stubs and carries its own mypy config.
                    overrides = { true, "--ignore-missing-imports" },
                },
            },
        },
    },
})

vim.lsp.config('sqls', {})

vim.lsp.config('hls', {
    capabilities = default_capabilities,
    cmd = { vim.fn.expand("~/.ghcup/bin/haskell-language-server-wrapper"), "--lsp" },
    filetypes = { 'haskell', 'lhaskell', 'cabal' },
    settings = {
        haskell = {
            formattingProvider = "ormolu",
            checkProject = true,
        },
    },
})

local ok, secret = pcall(require, "secret")
if ok and secret["grammarly"] ~= nil then
    vim.lsp.config('grammarly', {
        init_options = {
            clientId = secret["grammarly"].clientId,
        },
    })
end

vim.lsp.enable({
    "gopls",
    "lua_ls",
    "rust_analyzer",
    "ts_ls",
    "tsc",
    "volar",
    "denols",
    "pylsp",
    "sqls",
    "hls"
})
