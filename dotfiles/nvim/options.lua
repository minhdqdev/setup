-- Shared Neovim options, loaded from ~/.config/nvim/lua/config/options.lua via a
-- managed block. Keeping them here means a new machine inherits them without
-- hand-editing the LazyVim starter.

-- ---------------------------------------------------------------- providers --
-- LazyVim uses none of the node/perl/ruby providers; disabling them keeps
-- :checkhealth free of warnings that will never be actioned.
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0

-- Point the python3 provider at a dedicated venv holding a current pynvim,
-- rather than whatever distro-packaged (and usually outdated) copy is around.
local py_venv = vim.fn.expand("~/.local/share/nvim/venv/bin/python")
if vim.fn.executable(py_venv) == 1 then
  vim.g.python3_host_prog = py_venv
end

-- ---------------------------------------------------------------- clipboard --
-- Clipboard over SSH via OSC 52.
--
-- Neovim >= 0.10 already enables OSC 52 automatically over SSH, but the provider
-- chain in runtime/autoload/provider/clipboard.vim tests $TMUX *before* the OSC 52
-- branch. Inside tmux, tmux therefore always wins and yanks land in the remote
-- box's paste buffer instead of the local machine's clipboard. Setting
-- g:clipboard explicitly skips that autodetection.
if vim.env.SSH_TTY or vim.env.SSH_CONNECTION then
  local osc52 = require("vim.ui.clipboard.osc52")

  -- Most terminals (iTerm2 included) implement only the write half of OSC 52; a
  -- read query gets no reply and osc52.paste() blocks 1s, prints "Waiting for
  -- OSC 52 response...", then blocks 9s more before warning. Paste out of the
  -- unnamed register instead, which is what `p` would have used anyway.
  local function paste()
    return vim.split(vim.fn.getreg('"'), "\n")
  end

  vim.g.clipboard = {
    name = "OSC 52",
    copy = { ["+"] = osc52.copy("+"), ["*"] = osc52.copy("*") },
    paste = { ["+"] = paste, ["*"] = paste },
  }

  -- LazyVim leaves 'clipboard' empty over SSH so nvim's own OSC 52 autodetection
  -- can fire. We set g:clipboard by hand above, so syncing every yank is safe.
  vim.opt.clipboard = "unnamedplus"
end
