local YAML_FTS = {
    yaml = true,
    ["yaml.ansible"] = true,
    ["yaml.kubernetes"] = true,
}

local function format_yaml_visual_range()
    local buf = vim.api.nvim_get_current_buf()
    local l1 = vim.fn.line("v")
    local l2 = vim.fn.line(".")
    local s, e = math.min(l1, l2), math.max(l1, l2)
    -- Leave visual mode cleanly
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)

    if vim.fn.executable("yamlfmt") ~= 1 then
        vim.notify("yamlfmt nije instaliran (brew install yamlfmt).", vim.log.levels.WARN)
        return
    end

    local lines = vim.api.nvim_buf_get_lines(buf, s - 1, e, false)
    local min_indent = nil
    for _, line in ipairs(lines) do
        if line:match("%S") then
            local spaces = #(line:match("^( *)") or "")
            if not min_indent or spaces < min_indent then
                min_indent = spaces
            end
        end
    end
    min_indent = min_indent or 0
    local prefix = string.rep(" ", min_indent)

    local dedented = {}
    for _, line in ipairs(lines) do
        if line:match("%S") then
            dedented[#dedented + 1] = line:sub(min_indent + 1)
        else
            dedented[#dedented + 1] = ""
        end
    end

    local res = vim.system({ "yamlfmt", "-in" }, {
        stdin = table.concat(dedented, "\n") .. "\n",
        text = true,
    }):wait()

    if res.code ~= 0 then
        local err = vim.trim((res.stderr or "") ~= "" and res.stderr or (res.stdout or "nevalidan YAML"))
        vim.notify("yamlfmt nije mogao da formatira blok: " .. err, vim.log.levels.WARN)
        return
    end

    local raw = (res.stdout or ""):gsub("\r\n", "\n"):gsub("\n$", "")
    local formatted = vim.split(raw, "\n", { plain = true })
    local out = {}
    for _, line in ipairs(formatted) do
        if line:match("%S") then
            out[#out + 1] = prefix .. line
        else
            out[#out + 1] = ""
        end
    end

    vim.api.nvim_buf_set_lines(buf, s - 1, e, false, out)
end

return {
    "stevearc/conform.nvim",
    cmd = "ConformInfo",
    keys = {
        {
            "<leader>f",
            function()
                local m = vim.api.nvim_get_mode().mode:sub(1, 1)
                if (m == "v" or m == "V" or m == "\22") and YAML_FTS[vim.bo.filetype] then
                    format_yaml_visual_range()
                    return
                end
                require("conform").format({ async = true, lsp_format = "fallback" })
            end,
            mode = { "n", "v" },
            desc = "Format buffer or visual YAML block (Conform/yamlfmt)",
        },
    },
    opts = {
        formatters_by_ft = {
            bash = { "shfmt" },
            go = { "gofmt" },
            hcl = { "terraform_fmt" },
            json = { "prettier" },
            jsonc = { "prettier" },
            lua = { "stylua" },
            markdown = { "prettier" },
            sh = { "shfmt" },
            terraform = { "terraform_fmt" },
            yaml = function(bufnr)
                if vim.bo[bufnr].filetype == "yaml.jinja" then
                    return {}
                end
                return { "yamlfmt" }
            end,
            ["yaml.ansible"] = { "yamlfmt" },
            ["yaml.kubernetes"] = { "yamlfmt" },
            ["yaml.jinja"] = {}, -- do not run yamlfmt on Jinja templates
        },
        default_format_opts = {
            lsp_format = "fallback",
        },
    },
}
