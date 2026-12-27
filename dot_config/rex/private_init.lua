-- ~/.config/rex/init.lua
-- Mirrors ~/.config/tmux/{tmux,bindings}.conf
-- After editing:  rex config check && rex config reload

local prefix = "ctrl+a"
local terminal = "com.superlogical.terminal"
local shell = "com.superlogical.terminal.shell"

-- prefix + key
local function bind(key, action, args)
  rex.bind(prefix .. ">" .. key, action, args)
end

-- Foreground process of a pane (name, cwd, ...), or nil
local function foreground(block_id)
  local p = rex.block.call(terminal, "process", { block_id = block_id })
  return p and p.foreground
end

local function current_dir(ctx)
  local fg = foreground(ctx.block_id)
  return (fg and fg.cwd) or os.getenv("HOME")
end

-- Send a literal Ctrl+A (shell "start of line", or a nested tmux)
bind("ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- Tabs (tmux windows)
bind("c", "client.tab.new")
bind("n", "client.tab.next")
bind(",", "client.tab.rename")
bind("shift+7", "client.tab.close") -- &
for i = 1, 9 do
  bind(tostring(i), "client.tab.goto", { index = i })
end

-- Panes
bind("\\", "pane.split", { direction = "right" })
bind("-", "pane.split", { direction = "down" })
bind("x", "pane.close")
bind("e", "pane.close_others")          -- kill-pane -a
bind("m", "pane.zoom")
bind("z", "pane.zoom")
bind("shift+1", "pane.move_to_new_tab") -- !
for _, d in ipairs({ "left", "down", "up", "right" }) do
  bind(d, "pane.focus", { direction = d })
end

-- Sessions
bind("s", "session.switch")
bind("shift+4", "session.rename") -- $

-- Copy mode: v, ctrl+v and y are already Rex defaults
bind("[", "pane.copy_mode.enter")
bind("shift+p", "pane.paste")

-- Reload config
bind("r", "client.config.reload")

-- Resize: prefix + h/j/k/l, then keep pressing h/j/k/l (like tmux bind -r).
-- Esc, Enter or q leaves resize mode.
rex.mode("resize", { exclusive = true })

rex.action{
  name  = "resize_repeat",
  title = "Resize Pane (repeatable)",
  args  = { direction = "string" },
  run   = function(ctx, args)
    rex.client.queue("pane.resize", { direction = args.direction })
    rex.client.queue("client.mode.enter", { name = "resize" })
  end,
}

for key, d in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  bind(key, "resize_repeat", { direction = d })
  rex.bind("resize/" .. key, "pane.resize", { direction = d })
end
for _, key in ipairs({ "escape", "enter", "q" }) do
  rex.bind("resize/" .. key, "client.mode.exit")
end

-- prefix + o: open the pane's directory in Finder
rex.action{
  name  = "open_in_finder",
  title = "Open Directory in Finder",
  run   = function(ctx)
    rex.exec({ "/usr/bin/open", current_dir(ctx) })
  end,
}
bind("o", "open_in_finder")

-- prefix + p: floating shell, 80% x 80% (replaces tmux-floax)
local popups = {} -- one per tab, forgotten on config reload

local function list_blocks(session_id)
  local res, err = rex.session.list_blocks({ session_id = session_id })
  if not res then error(err, 0) end
  return res.blocks
end

local function find_block(blocks, id)
  for _, b in ipairs(blocks) do
    if b.block_id == id then return b end
  end
end

local function set_popup(session_id, layer_id, state)
  local res, err = rex.session.set_layer_state({
    session_id = session_id,
    layer_id = layer_id,
    state = state,
    focus = state == "normal",
  })
  if not res then error(err, 0) end
end

rex.action{
  name  = "toggle_popup",
  title = "Toggle Floating Shell",
  run   = function(ctx)
    local before = list_blocks(ctx.session_id)
    local here = find_block(before, ctx.block_id)
    if not here then return end
    local tab = here.window_id

    local popup = popups[tab] and find_block(before, popups[tab])
    if popup and popup.layer_id then
      local hide = ctx.block_id == popup.block_id
      set_popup(ctx.session_id, popup.layer_id, hide and "minimized" or "normal")
      return
    end

    local res, err = rex.session.new_layer({
      session_id = ctx.session_id,
      window_id = tab,
      bounds = { 0.1, 0.1, 0.8, 0.8 },
      layout = rex.layout.block{ flavor = shell, options = { cwd = current_dir(ctx) } },
      focus = true,
    })
    if not res then error(err, 0) end

    -- Remember the block that did not exist a moment ago
    for _, b in ipairs(list_blocks(ctx.session_id)) do
      if not find_block(before, b.block_id) then popups[tab] = b.block_id end
    end
  end,
}
bind("p", "toggle_popup")

-- Ctrl+h/j/k/l: move between panes (like vim-tmux-navigator).
-- In Neovim/Vim/fzf the key goes to the program instead.
local passthrough = { nvim = true, vim = true, vi = true, view = true, fzf = true }

for key, d in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("ctrl+" .. key, function(ctx)
    local fg = foreground(ctx.block_id)
    if fg and passthrough[fg.name] then return false end
    rex.client.queue("pane.focus", { direction = d })
    return true
  end)
end

-- From Ghostty: ctrl+shift+m (Ghostty: toggle_maximize; Rex: full screen)
rex.bind("ctrl+shift+m", "client.window.fullscreen.toggle")
