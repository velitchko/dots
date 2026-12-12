-- SPDX-License-Identifier: GPL-3.0-or-later
-- Local inline code completion (ghost text) from Ollama, via minuet-ai.nvim.
--
-- Per machine, run once:  ~/Scripts/intelligence.sh complete
-- It picks a FIM model for the hardware (Mellum 4B on CPU, a bigger coder on a
-- GPU), registers it in Ollama as `kessel-complete` and writes the sizes this
-- file reads (~/.local/state/kessel/ai/complete.json). Without that file the
-- plugin isn't loaded at all, so machines without a local model stay quiet.
--
-- Why minuet and not llm.nvim: minuet sends the code before and after the
-- cursor separately (OpenAI `suffix`), so Ollama's model template decides the
-- token order. Mellum is suffix-first (SPM); llm.nvim can only build
-- prefix-first prompts.
--
--   <Tab>   accept the whole suggestion (LazyVim's ai_accept, like Copilot)
--   <A-a>   accept one line       <A-w>  accept one word
--   <A-]>   next / ask now        <A-[>  previous      <A-e>  dismiss
local state_file = vim.fn.stdpath("state"):gsub("/nvim$", "") .. "/kessel/ai/complete.json"

local function read_state()
  local ok, lines = pcall(vim.fn.readfile, state_file)
  if not ok or #lines == 0 then return nil end
  local okj, data = pcall(vim.json.decode, table.concat(lines, "\n"))
  return okj and type(data) == "table" and data or nil
end

local cfg = read_state()

return {
  {
    "milanglacier/minuet-ai.nvim",
    cond = cfg ~= nil,
    event = "InsertEnter",
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = function()
      LazyVim.cmp.actions.ai_accept = function()
        local vt = require("minuet.virtualtext")
        if vt.action.is_visible() then
          LazyVim.create_undo()
          vim.schedule(vt.action.accept)
          return true
        end
      end
      return {
        provider = "openai_fim_compatible",
        n_completions = 1, -- one request per keystroke pause: local compute is the bottleneck
        context_window = cfg.context_window or 3000, -- characters around the cursor
        request_timeout = cfg.request_timeout or 4,
        throttle = 800,
        debounce = 300,
        notify = "error",
        virtualtext = {
          auto_trigger_ft = { "*" },
          auto_trigger_ignore_ft = { "snacks_picker_input", "snacks_input", "neo-tree", "lazy", "mason", "help" },
          keymap = {
            accept_line = "<A-a>",
            accept_word = "<A-w>",
            next = "<A-]>",
            prev = "<A-[>",
            dismiss = "<A-e>",
          },
        },
        provider_options = {
          openai_fim_compatible = {
            -- Ollama needs no key, but minuet requires the *name* of a set env variable.
            api_key = "TERM",
            name = "Ollama",
            end_point = cfg.endpoint or "http://localhost:11434/v1/completions",
            model = cfg.model or "kessel-complete",
            stream = true,
            optional = { max_tokens = cfg.max_tokens or 64, temperature = 0.1, top_p = 0.9 },
          },
        },
      }
    end,
  },
}
