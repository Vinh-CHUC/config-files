-- Staged `@file:L1-L5` refs, flushed into one OpenCode prompt by <leader>oo
---@type string[]
local opencode_refs = {}

---@param ref string? e.g. "src/a.py:L10-L20"; nil (unnamed buffer) is ignored
---@param note string? free text appended after the ref, e.g. "this loop is O(n^2)"
local function stage_ref(ref, note)
  if not ref then return end
  local entry = "@" .. ref .. ((note and note ~= "") and (" " .. note) or "")
  table.insert(opencode_refs, entry)
end

---Multi-line editor float. <cr> (normal) / <C-s> confirms, q / <Esc> (normal) cancels.
---@param title string
---@param lines string[]
---@param on_confirm fun(lines: string[])
local function edit_lines(title, lines, on_confirm)
  local function confirm(self)
    local edited = vim.api.nvim_buf_get_lines(self.buf, 0, -1, false)
    vim.cmd.stopinsert()
    self:close()
    on_confirm(edited)
  end
  local win = Snacks.win({
    title = title .. "(<cr>/<C-s> ok, q cancel) ",
    text = lines,
    width = 0.6,
    height = 0.3,
    border = "rounded",
    ft = "markdown",
    wo = { wrap = true },
    keys = {
      q = "close",
      ["<esc>"] = "close",
      ["<cr>"] = { confirm, mode = "n" },
      ["<c-s>"] = { confirm, mode = { "n", "i" } },
    },
  })
  -- Cursor at end, ready to type
  vim.api.nvim_win_set_cursor(win.win, { math.max(#lines, 1), 1e5 })
  vim.cmd.startinsert({ bang = true })
end

return {
  -- {
  --   'milanglacier/minuet-ai.nvim',
  --   config = function()
  --     require('minuet').setup {
  --       virtualtext = {
  --         auto_trigger_ft = { 'python', 'cpp', 'rust', 'lua', 'typescript' },
  --         keymap = {
  --           -- accept whole completion
  --           accept = '<leader>cca',
  --           -- accept one line
  --           accept_line = '<leader>ccl',
  --           -- accept n lines (prompts for number)
  --           -- e.g. "<leader>ccn 2 CR" will accept 2 lines
  --           accept_n_lines = '<leader>ccn',
  --           -- Cycle to prev completion item, or manually invoke completion
  --           prev = '<leader>cck',
  --           -- Cycle to next completion item, or manually invoke completion
  --           next = '<leader>ccj',
  --           dismiss = '<leader>ccd',
  --         },
  --       },
  --       provider = 'openai_compatible',
  --       request_timeout = 2.5,
  --       throttle = 1500, -- Increase to reduce costs and avoid rate limits
  --       debounce = 600, -- Increase to reduce costs and avoid rate limits
  --       provider_options = {
  --         openai_compatible = {
  --           api_key = 'OPENROUTER_API_KEY',
  --           end_point = 'https://openrouter.ai/api/v1/chat/completions',
  --           model = 'deepseek/deepseek-v4-flash',
  --           name = 'Openrouter',
  --           optional = {
  --             max_tokens = 128,
  --             top_p = 0.8,
  --             provider = {
  --               -- Prioritize throughput for faster completion
  --               sort = 'throughput',
  --             },
  --             -- disable thinking to avoid first token latency
  --             reasoning_effort = 'none'
  --           },
  --         },
  --       },
  --     }
  --   end,
  -- },

  {
    "nickjvandyke/opencode.nvim",
    -- No `version`: tracks "main", which supports OpenCode v2 (stable releases are v1-only)
    dependencies = {
      {
        -- `snacks.nvim` integration is recommended, but optional
        ---@module "snacks" <- Loads `snacks.nvim` types for configuration intellisense
        "folke/snacks.nvim",
        optional = true,
        opts = {
          input = {
            enabled = true, -- Enhances Ask
          },
          picker = {
            enabled = true, -- Enhances Select
          },
        },
      },
    },
    config = function()
      local opencode_cmd = 'opencode'
      ---@type snacks.terminal.Opts
      local snacks_terminal_opts = {
        win = {
          position = 'right',
          enter = false,
        },
      }
      ---@type opencode.Opts
      vim.g.opencode_opts = {
        server = {
          start = function()
            require('snacks.terminal').open(opencode_cmd, snacks_terminal_opts)
          end,
        },
      }

      vim.keymap.set(
        { "n", "x" },
        "<leader>os",
        function()
          local suffix = vim.fn.mode() == "n" and "_" or ""
          -- Trailing "..." opens `ask()` instead of sending immediately,
          -- so you can keep typing your message before submitting.
          return require("opencode").operator("@this ...") .. suffix
        end,
        { desc = "Send to OpenCode", expr = true }
      )

      -- Stage current line / visual line range as a ref
      vim.keymap.set({ "n", "x" }, "<leader>oa", function()
        local l1, l2 = vim.fn.line("."), vim.fn.line("v")
        if vim.fn.mode() == "n" then l2 = l1 end
        -- Capture the ref now: the range is gone once input() takes focus
        local ref = require("opencode").format({
          buf = 0,
          from = { math.min(l1, l2) },
          to = { math.max(l1, l2) },
          rel = vim.fn.getcwd(),
        })
        -- "x" runs it now (not queued), else the Esc lands inside the input popup
        vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
        -- One ref per line: a proxy for what <leader>oo will send (staged refs + new ref).
        -- <cr> (normal) / <C-s> replaces the staged list with the edited lines; q / Esc cancels
        local parts = vim.list_extend({}, opencode_refs)
        if ref then table.insert(parts, "@" .. ref) end
        edit_lines(" Staged refs ", parts, function(lines)
          opencode_refs = vim.tbl_filter(function(l) return vim.trim(l) ~= "" end, lines)
        end)
      end, { desc = "Stage range for OpenCode (+ note)" })

      -- Flush: staged refs + empty last line for the question; the whole buffer is sent.
      -- (opencode's own "..." ask is single-line, so we send a plain prompt instead)
      vim.keymap.set("n", "<leader>oo", function()
        local lines = vim.list_extend({}, opencode_refs)
        table.insert(lines, "")
        edit_lines(" Ask OpenCode ", lines, function(edited)
          local text = vim.trim(table.concat(edited, "\n"))
          if text == "" then return end
          opencode_refs = {}
          require("opencode").prompt(text)
        end)
      end, { desc = "Ask OpenCode with staged refs" })

      vim.keymap.set("n", "<leader>oc", function()
        opencode_refs = {}
      end, { desc = "Clear staged OpenCode refs" })

      vim.keymap.set(
        "n",
        "<leader>ob",
        function() require("opencode").prompt("@buffer ") end,
        { desc = "Send buffer to OpenCode" }
      )

      vim.keymap.set(
        { 'n', 't' }, '<leader>ot',
        function()
          require('snacks.terminal').toggle(opencode_cmd, snacks_terminal_opts)
        end,
        { desc = 'Toggle OpenCode' }
      )

      -- Show the terminal when OpenCode starts executing
      vim.api.nvim_create_autocmd('User', {
        pattern = { 'OpencodeEvent:session.execution.started' },
        callback = function()
          local win = require('snacks.terminal').get(opencode_cmd, { create = false })
          if win then
            win:show()
          end
        end,
      })
    end,
  },
}
