local PARENT_SNAP_FTS = {
    ["yaml.ansible"] = true,
    ["yaml.kubernetes"] = true,
}

local function is_yaml_ft(ft)
    return ft == "yaml" or (type(ft) == "string" and ft:match("^yaml%.") ~= nil and ft ~= "yaml.jinja")
end

local function format_yaml_visual_range()
    local buf = vim.api.nvim_get_current_buf()
    local m = vim.api.nvim_get_mode().mode:sub(1, 1)
    local l1, l2
    if m == "v" or m == "V" or m == "\22" then
        l1 = vim.fn.line("v")
        l2 = vim.fn.line(".")
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    else
        -- Which-Key v3 exits Visual mode before invoking the callback; use last visual marks
        l1 = vim.fn.line("'<")
        l2 = vim.fn.line("'>")
    end
    local s, e = math.min(l1, l2), math.max(l1, l2)
    if s < 1 or e < s then
        vim.notify("Nema aktivne Visual selekcije za YAML formatiranje.", vim.log.levels.WARN)
        return
    end

    if vim.fn.executable("yamlfmt") ~= 1 then
        vim.notify("yamlfmt nije instaliran (brew install yamlfmt).", vim.log.levels.WARN)
        return
    end

    local lines = vim.api.nvim_buf_get_lines(buf, s - 1, e, false)
    local min_indent = nil
    local first_nonempty = nil
    for _, line in ipairs(lines) do
        if line:match("%S") then
            if not first_nonempty then
                first_nonempty = line
            end
            local spaces = #(line:match("^( *)") or "")
            if not min_indent or spaces < min_indent then
                min_indent = spaces
            end
        end
    end
    min_indent = min_indent or 0

    -- For K8s & Ansible YAML, align a selected child block to the generic YAML parent key (`...:`)
    -- directly above it (no hardcoded key names).
    local target_indent = min_indent
    if PARENT_SNAP_FTS[vim.bo[buf].filetype] then
        for i = s - 1, 1, -1 do
            local prev = vim.api.nvim_buf_get_lines(buf, i - 1, i, false)[1] or ""
            local stripped = prev:gsub("%s+#.*$", "")
            if stripped:match("%S") and not prev:match("^%s*#") then
                if stripped:match(":%s*$") then
                    local prev_spaces = #(prev:match("^( *)") or "")
                    if prev:match("^%s*-%s+") then
                        local is_list_child = first_nonempty and first_nonempty:match("^%s*-%s+") ~= nil
                        target_indent = prev_spaces + (is_list_child and 4 or 2)
                    else
                        target_indent = prev_spaces + 2
                    end
                end
                break
            end
        end
    end
    local prefix = string.rep(" ", target_indent)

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
        vim.notify("yamlfmt (linije " .. s .. "-" .. e .. "): " .. err, vim.log.levels.WARN)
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

    local changed = (#out ~= #lines)
    if not changed then
        for i = 1, #out do
            if out[i] ~= lines[i] then
                changed = true
                break
            end
        end
    end

    local diag_count = 0
    for _, d in ipairs(vim.diagnostic.get(buf)) do
        local dl = (d.lnum or -1) + 1
        if dl >= s and dl <= e then
            diag_count = diag_count + 1
        end
    end

    if not changed then
        if diag_count > 0 then
            vim.notify(
                string.format(
                    "yamlfmt nema izmena (linije %d-%d), ali LSP prijavljuje %d gresaka u ovom bloku — vidi ]d ili <Space>qb.",
                    s,
                    e,
                    diag_count
                ),
                vim.log.levels.WARN
            )
        else
            vim.notify(
                string.format("yamlfmt nema izmena za linije %d-%d (za pomeranje levo/desno: V + < ili >).", s, e),
                vim.log.levels.INFO
            )
        end
        return
    end

    vim.api.nvim_buf_set_lines(buf, s - 1, e, false, out)
    if diag_count > 0 then
        vim.notify(
            string.format("Formatiran YAML blok (linije %d-%d), ali LSP jos ima %d upozorenja/gresaka — vidi ]d.", s, e, diag_count),
            vim.log.levels.WARN
        )
    else
        vim.notify(string.format("Formatiran YAML blok (linije %d-%d).", s, e), vim.log.levels.INFO)
    end
end

return {
    "stevearc/conform.nvim",
    event = { "BufReadPre", "BufNewFile" },
    cmd = "ConformInfo",
    keys = {
        {
            "<leader>f",
            function()
                require("conform").format({ async = true, lsp_format = "fallback" }, function(err)
                    if err then
                        vim.notify("Format greska: " .. tostring(err), vim.log.levels.WARN)
                    end
                end)
            end,
            mode = "n",
            desc = "Format buffer (Conform/LSP)",
        },
        {
            "<leader>f",
            function()
                if is_yaml_ft(vim.bo.filetype) then
                    format_yaml_visual_range()
                    return
                end
                require("conform").format({ async = true, lsp_format = "fallback" }, function(err)
                    if err then
                        vim.notify("Format greska: " .. tostring(err), vim.log.levels.WARN)
                    end
                end)
            end,
            mode = "x",
            desc = "Format visual selection (Conform/yamlfmt)",
        },
    },
    opts = {
        formatters_by_ft = {
            bash = { "shfmt" },
            go = { "gofmt" },
            hcl = function(bufnr)
                local name = vim.api.nvim_buf_get_name(bufnr):lower()
                if
                    vim.fn.executable("packer") == 1
                    and (name:match("%.pkr%.hcl$") or name:match("%.pkrvars%.hcl$") or name:find("packer", 1, true))
                then
                    return { "packer_fmt" }
                end
                return { "terraform_fmt" }
            end,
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
        formatters = {
            packer_fmt = {
                command = "packer",
                args = { "fmt", "-" },
                stdin = true,
            },
        },
        default_format_opts = {
            lsp_format = "fallback",
        },
    },
}
