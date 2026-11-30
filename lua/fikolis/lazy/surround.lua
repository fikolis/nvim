return {
    "kylechui/nvim-surround",
    version = "*",
    event = "VeryLazy",
    opts = {
        surrounds = {
            -- Ansible YAML Jinja2 variable: something -> "{{ something }}"
            ["j"] = {
                add = { '"{{ ', ' }}"' },
                find = '"{{.-}}"',
                delete = '^("{{ ?)().-( ?}}")()$',
            },
            -- Unquoted Jinja2 expression: something -> {{ something }}
            ["J"] = {
                add = { "{{ ", " }}" },
                find = "{{.-}}",
                delete = "^({{ ?)().-( ?}})()$",
            },
            -- Jinja2 block/statement: if x -> {% if x %}
            ["%"] = {
                add = { "{% ", " %}" },
                find = "{%%.-%%}",
                delete = "^({%% ?)().-( ?%%})()$",
            },
        },
    },
}
