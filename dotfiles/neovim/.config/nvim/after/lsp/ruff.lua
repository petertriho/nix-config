---@type vim.lsp.Config
return {
    -- capabilities = {
    --     general = {
    --         positionEncodings = { "utf-16" },
    --     },
    -- },
    init_options = {
        settings = {
            configuration = vim.fn.expand("$HOME/.config/nvim/code/ruff.toml"),
            -- A project's own Ruff config wins. The file above applies only when a project has none.
            configurationPreference = "filesystemFirst",
            organizeImports = true,
            showSyntaxErrors = true,
            codeAction = {
                disableRuleComment = { enable = false },
                fixViolation = { enable = false },
            },
            format = {
                preview = false,
            },
            lint = {
                enable = true,
            },
        },
    },
    on_attach = function(client, bufnr)
        local function exec_document_cmd(command)
            -- The server rejects a stale `version`, so send the real buffer version.
            local version = vim.lsp.util.buf_versions[bufnr]
            if version == nil then
                version = vim.api.nvim_buf_get_changedtick(bufnr)
            end
            client:exec_cmd({
                command = command,
                arguments = { { uri = vim.uri.from_buf(bufnr), version = version } },
            })
        end

        vim.api.nvim_buf_create_user_command(bufnr, "RuffAutoFix", function()
            exec_document_cmd("ruff.applyAutofix")
        end, { desc = "Auto-fix" })

        vim.api.nvim_buf_create_user_command(bufnr, "RuffOrganizeImports", function()
            exec_document_cmd("ruff.applyOrganizeImports")
        end, { desc = "Organize Imports" })

        vim.keymap.set("n", "gro", "<CMD>RuffOrganizeImports<CR>", { buffer = bufnr, desc = "Organize Imports" })

        require("peter.lsp.util").disable_capabilities_for_server(client)
    end,
}
