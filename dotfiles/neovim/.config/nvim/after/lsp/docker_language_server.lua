---@type vim.lsp.Config
return {
    init_options = {
        -- Telemetry is on by default. It sends hashed Git remotes and file paths, and crash
        -- reports to BugSnag: https://github.com/docker/docker-language-server/blob/main/TELEMETRY.md
        telemetry = "off",
    },
}
