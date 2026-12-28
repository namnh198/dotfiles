-- ~/.config/rex/init.lua
-- Rex key bindings and custom actions (prefix: Ctrl+A)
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

-- Send a literal Ctrl+A (shell "start of line")
bind("ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- Tabs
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
bind("e", "pane.close_others") -- close all other panes
bind("shift+m", "pane.zoom")
bind("z", "pane.zoom")
bind("shift+1", "pane.move_to_new_tab") -- !
for _, d in ipairs({ "left", "down", "up", "right" }) do
	bind(d, "pane.focus", { direction = d })
end

-- prefix + Shift+h/j/k/l: move (swap) the pane
for key, d in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	bind("shift+" .. key, "pane.move", { direction = d })
end

-- Sessions
bind("s", "session.switch")
bind("shift+4", "session.rename") -- $

-- Copy mode: v, ctrl+v and y are already Rex defaults
bind("[", "pane.copy_mode.enter")
bind("shift+p", "pane.paste")

-- Reload config
bind("r", "client.config.reload")

-- Resize: prefix + h/j/k/l, then keep pressing h/j/k/l.
-- Esc, Enter or q leaves resize mode.
rex.mode("resize", { exclusive = true })

rex.action({
	name = "resize_repeat",
	title = "Resize Pane (repeatable)",
	args = { direction = "string" },
	run = function(_, args)
		rex.client.queue("pane.resize", { direction = args.direction })
		rex.client.queue("client.mode.enter", { name = "resize" })
	end,
})

for key, d in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	bind(key, "resize_repeat", { direction = d })
	rex.bind("resize/" .. key, "pane.resize", { direction = d })
end
for _, key in ipairs({ "escape", "enter", "q" }) do
	rex.bind("resize/" .. key, "client.mode.exit")
end

-- prefix + o: open the pane's directory in Finder
rex.action({
	name = "open_in_finder",
	title = "Open Directory in Finder",
	run = function(ctx)
		rex.exec({ "/usr/bin/open", current_dir(ctx) })
	end,
})
bind("o", "open_in_finder")

-- prefix + p: floating shell, 80% x 80%
local popups = {} -- one per tab, forgotten on config reload

local function list_blocks(session_id)
	local res, err = rex.session.list_blocks({ session_id = session_id })
	if not res then
		error(err, 0)
	end
	return res.blocks
end

local function find_block(blocks, id)
	for _, b in ipairs(blocks) do
		if b.block_id == id then
			return b
		end
	end
end

local function set_popup(session_id, layer_id, state)
	local res, err = rex.session.set_layer_state({
		session_id = session_id,
		layer_id = layer_id,
		state = state,
		focus = state == "normal",
	})
	if not res then
		error(err, 0)
	end
end

rex.action({
	name = "toggle_popup",
	title = "Toggle Floating Shell",
	run = function(ctx)
		local before = list_blocks(ctx.session_id)
		local here = find_block(before, ctx.block_id)
		if not here then
			return
		end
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
			layout = rex.layout.block({ flavor = shell, options = { cwd = current_dir(ctx) } }),
			focus = true,
		})
		if not res then
			error(err, 0)
		end

		-- Remember the block that did not exist a moment ago
		for _, b in ipairs(list_blocks(ctx.session_id)) do
			if not find_block(before, b.block_id) then
				popups[tab] = b.block_id
			end
		end
	end,
})
bind("p", "toggle_popup")

-- Ctrl+h/j/k/l: move between panes.
-- In Neovim/Vim/fzf the key goes to the program instead.
local passthrough = { nvim = true, vim = true, vi = true, view = true, fzf = true }

for key, d in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind("ctrl+" .. key, function(ctx)
		local fg = foreground(ctx.block_id)
		if fg and passthrough[fg.name] then
			return false
		end
		-- rex.client.queue only works inside actions, so call the session API here
		local _, err = rex.session.focus_direction({ direction = d })
		if err then
			error(err, 0)
		end
		return true
	end)
end

-- From Ghostty: ctrl+shift+m (Ghostty: toggle_maximize; Rex: full screen)
rex.bind("ctrl+q", "client.window.fullscreen.toggle")
rex.bind("ctrl+'", "com.superlogical.terminal.clear")

-- prefix + m: minimize the focused floating pane, or restore a minimized one
-- (an fzf picker appears when several are hidden).
-- From github.com/omerxx/dotfiles (rex/init.lua)
local function float_window(ctx)
	local view = assert(rex.session.view({ session_id = ctx.session_id }))
	for _, window in ipairs(view.windows or {}) do
		if not ctx.block_id and window.window_id == view.active_window_id then
			return window
		end
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				if block.block_id == ctx.block_id then
					return window
				end
			end
		end
	end
	error("The source pane is no longer in a tab")
end

local function float_picker(ctx, window, label, command)
	return assert(rex.session.new_layer({
		session_id = ctx.session_id,
		window_id = window.window_id,
		bounds = { 0.1, 0.1, 0.8, 0.8 },
		focus = true,
		layout = rex.layout.block({
			flavor = "com.superlogical.terminal.shell",
			label = label,
			options = { command = command, exit = { on_completion = true } },
		}),
	}))
end

rex.action({
	name = "float_restore",
	title = "Restore Floating Pane",
	args = { layer_id = "string" },
	run = function(ctx, args)
		return assert(rex.call("session.set_layer_state", {
			session_id = ctx.session_id,
			layer_id = args.layer_id,
			state = "normal",
			focus = true,
		}))
	end,
})

rex.action({
	name = "float_minimize_restore",
	title = "Minimize or Restore Floating Pane",
	run = function(ctx)
		local window = float_window(ctx)
		local focused = ctx.block_id or window.focused_block_id
		local hidden = {}
		for _, layer in ipairs(window.layers or {}) do
			if layer.kind == "floating" then
				if layer.state == "minimized" then
					hidden[#hidden + 1] = layer
				else
					for _, block in ipairs(layer.blocks or {}) do
						if block.block_id == focused then
							return assert(rex.call("session.set_layer_state", {
								session_id = ctx.session_id,
								layer_id = layer.layer_id,
								state = "minimized",
							}))
						end
					end
				end
			end
		end
		if #hidden == 0 then
			return
		end
		if #hidden == 1 then
			return assert(rex.invoke("float_restore", { layer_id = hidden[1].layer_id }))
		end
		local rows = {}
		for index, layer in ipairs(hidden) do
			local labels = {}
			for _, block in ipairs(layer.blocks or {}) do
				labels[#labels + 1] = (block.label or block.block_id):gsub("[%c]", " ")
			end
			rows[#rows + 1] = layer.layer_id .. "\t" .. index .. ": " .. table.concat(labels, " | ")
		end
		return float_picker(ctx, window, "Restore minimized pane", {
			"/bin/bash",
			"-c",
			[=[
set -e
# Ignore global fzf customizations so this picker stays self-contained.
if selected=$(printf '%s\n' "$2" | FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE=/dev/null \
  fzf --no-multi --delimiter=$'\t' --with-nth=2.. --layout=reverse \
    --prompt='Restore pane > ' --header='Enter: restore | Esc: cancel'); then
  rex do -s "$1" float_restore layer_id="${selected%%$'\t'*}"
else
  status=$?
  if [ "$status" -ne 1 ] && [ "$status" -ne 130 ]; then exit "$status"; fi
fi
]=],
			"rex-restore",
			ctx.session_id,
			table.concat(rows, "\n"),
		})
	end,
})
bind("m", "float_minimize_restore")
