return {
    "mfussenegger/nvim-lint",
    event = { "BufReadPost", "BufNewFile", "BufWritePost" },
    config = function()
        local lint = require("lint")
        local yamllint_cfg = "{extends: relaxed, rules: {"
            .. "line-length: disable, "
            .. "comments: disable, "
            .. "comments-indentation: disable, "
            .. "trailing-spaces: disable, "
            .. "new-line-at-end-of-file: disable, "
            .. "document-start: disable, "
            .. "indentation: {spaces: 2, indent-sequences: consistent, level: error}"
            .. "}}"
        lint.linters.yamllint.args = { "-f", "parsable", "-d", yamllint_cfg, "-" }

        lint.linters_by_ft = {
            bash = { "shellcheck" },
            dockerfile = { "hadolint" },
            sh = { "shellcheck" },
            terraform = { "tflint" },
            yaml = { "yamllint" },
            ["yaml.ansible"] = { "yamllint" }, -- live stdin indentation/syntax check (works before :w too)
            ["yaml.kubernetes"] = { "yamllint" }, -- live stdin indentation/syntax check
            ["yaml.jinja"] = {}, -- do not run yamllint on Jinja templates
        }

        local function try_lint_available()
            local names = lint._resolve_linter_by_ft(vim.bo.filetype)
            local available = {}
            for _, name in ipairs(names) do
                local linter = lint.linters[name]
                if linter then
                    local cmd = type(linter.cmd) == "function" and linter.cmd() or linter.cmd
                    if cmd and vim.fn.executable(cmd) == 1 then
                        table.insert(available, name)
                    end
                end
            end
            if #available > 0 then
                lint.try_lint(available)
            end
        end

        local lint_timer = nil
        local function schedule_lint()
            if lint_timer then
                lint_timer:stop()
                lint_timer:close()
            end
            lint_timer = vim.uv.new_timer()
            lint_timer:start(
                350,
                0,
                vim.schedule_wrap(function()
                    if lint_timer then
                        lint_timer:stop()
                        lint_timer:close()
                        lint_timer = nil
                    end
                    try_lint_available()
                end)
            )
        end

        vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "InsertLeave", "TextChanged" }, {
            group = vim.api.nvim_create_augroup("FikolisLint", { clear = true }),
            callback = schedule_lint,
        })
    end,
}
